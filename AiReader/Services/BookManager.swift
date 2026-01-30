import Foundation
import SwiftUI
import Combine
import SwiftData
import os

enum BookManagerError: Error, LocalizedError {
    case parseFailed
    case copyFailed(Error)
    case alreadyExists
    
    var errorDescription: String? {
        switch self {
        case .parseFailed:
            return "Не удалось распарсить файл FB2"
        case .copyFailed(let error):
            return "Ошибка при копировании: \(error.localizedDescription)"
        case .alreadyExists:
            return "Книга уже существует в библиотеке"
        }
    }
}

@MainActor
class BookManager: ObservableObject {
    @Published var books: [Book] = []
    @Published var folders: [Folder] = []
    @Published var isLoading: Bool = false
    @Published var errorMessage: String? = nil
    
    private let databaseService: DatabaseService
    
    // Cover cache - nonisolated to avoid MainActor isolation issues in Swift 6
    private nonisolated(unsafe) let coverCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 50 
        return cache
    }()
    
    private var saveTask: Task<Void, Never>?
    private var pendingSave: (bookId: UUID, position: Int, total: Int?)?
    
    init(modelContainer: ModelContainer) {
        self.databaseService = DatabaseService(modelContainer: modelContainer)
        StorageService.ensureDirectoriesExist()
        
        Task {
            await loadBooks()
        }
    }
    
    func importBook(from sourceURL: URL) async -> Bool {
        guard sourceURL.startAccessingSecurityScopedResource() else {
            errorMessage = "Не удалось получить доступ к файлу"
            return false
        }
        defer { sourceURL.stopAccessingSecurityScopedResource() }
        
        guard ParserFactory.isSupported(sourceURL) else {
            errorMessage = AppConfiguration.FileTypes.unsupportedErrorMessage
            return false
        }
        
        let fileName = sourceURL.lastPathComponent
        if fileName.contains("..") || fileName.contains("/") || fileName.contains("\\") {
             errorMessage = "Некорректное имя файла"
             return false
        }
        
        let destinationURL = StorageService.bookURL(for: fileName)
        
        do {
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
            
            // FB2 Optimized Streaming Import
            if fileName.lowercased().hasSuffix("fb2") {
                return await importFB2Streaming(at: destinationURL, fileName: fileName)
            }
            
            // Standard Import for other formats
            let result = await parseImportedBook(at: destinationURL, fileName: fileName)
            
            switch result {
            case .success(let (newBook, content)):
                 if books.contains(where: { $0.fileName == newBook.fileName }) {
                     errorMessage = BookManagerError.alreadyExists.errorDescription
                     return false
                 }
                 
                 do {
                     // CACHE: Save fast JSON format
                     try saveToCache(content: content, for: newBook)
                     
                     try await databaseService.saveBook(newBook, content: content)
                     await loadBooks()
                     return true
                 } catch {
                     errorMessage = "Ошибка сохранения: \(error.localizedDescription)"
                     try? FileManager.default.removeItem(at: destinationURL)
                     return false
                 }
            case .failure(let error):
                errorMessage = error.localizedDescription
                try? FileManager.default.removeItem(at: destinationURL)
                return false
            }
        } catch {
            errorMessage = BookManagerError.copyFailed(error).errorDescription
            return false
        }
    }
    
    // MARK: - Streaming Import
    
    private func importFB2Streaming(at url: URL, fileName: String) async -> Bool {
        // Parsing heavy FB2 files in streaming mode to save RAM
        
        // 1. Check if book exists
        if books.contains(where: { $0.fileName == fileName }) {
            errorMessage = BookManagerError.alreadyExists.errorDescription
            return false
        }
        
        let parser = FB2Parser()
        
        // 2. Parse metadata first (fast)
        guard let (tempBook, _) = parser.parseFile(at: url, loadImages: false, metadataOnly: true) else {
             errorMessage = BookManagerError.parseFailed.localizedDescription
             try? FileManager.default.removeItem(at: url)
             return false
        }
        
        var bookToSave = tempBook
        bookToSave.fileName = fileName
        
        // 3. Extract Cover (fast)
        if let coverData = parser.parseCover(at: url) {
             self.saveCover(data: coverData, fileName: fileName)
        }
        
        // Capture service locally to avoid capturing self in detached task for this property
        let dbService = self.databaseService
        
        do {
            // 4. Create DB Entry
            let bookId = try await dbService.createBookEntry(bookToSave)
            
            
            // 5. Stream Content
            // Create parser on MainActor, then use it in detached task
            // FB2Parser is @unchecked Sendable, so this is safe
            
            try await Task.detached(priority: .userInitiated) { 
                nonisolated(unsafe) let streamParser = FB2Parser()
                var savedCount = 0
                
                // Parse and save in batches
                let result = streamParser.parseFileAndSave(at: url) { batch in
                    // This block is called synchronously by XMLParser.
                    // We must wait for the async DB save to complete to ensure order and avoid memory buildup.
                    
                    let semaphore = DispatchSemaphore(value: 0)
                    
                    Task {
                        try? await dbService.saveParagraphBatch(bookId: bookId, paragraphs: batch, startIndex: savedCount)
                        semaphore.signal()
                    }
                    
                    semaphore.wait()
                    savedCount += batch.count
                }
                
                guard let (_, chapters) = result else {
                     throw BookManagerError.parseFailed
                }
                
                // 6. Finalize
                try await dbService.finalizeBookImport(bookId: bookId, totalParagraphs: savedCount, chapters: chapters)
                
            }.value
            
            // 7. Refresh list
            await loadBooks()
            return true
            
        } catch {
            errorMessage = "Ошибка импорта FB2: \(error.localizedDescription)"
            try? FileManager.default.removeItem(at: url)
            return false
        }
    }
    
    // MARK: - Caching Logic
    
    private func getCachedContentURL(for book: Book) -> URL {
        StorageService.cachedContentURL(for: book.id)
    }
    
    private func saveToCache(content: BookContent, for book: Book) throws {
        let cacheURL = getCachedContentURL(for: book)
        let data = try JSONEncoder().encode(content)
        try data.write(to: cacheURL)
    }

    private func parseImportedBook(at url: URL, fileName: String) async -> Result<(Book, BookContent), Error> {
        return await MainActor.run {
            guard let parser = ParserFactory.parser(for: url),
                  let (book, content) = parser.parse(at: url) else {
                return .failure(BookManagerError.parseFailed)
            }
            
            // Extract cover if supported
            if let coverData = parser.extractCover(at: url) {
                self.saveCover(data: coverData, fileName: fileName)
            }
            
            var newBook = book
            newBook.fileName = fileName
            newBook.totalParagraphs = content.paragraphs.count
            
            return .success((newBook, content))
        }
    }

    private func saveCover(data: Data, fileName: String) {
        let coverUrl = StorageService.coverURL(for: fileName)
        try? data.write(to: coverUrl)
    }
    
    func loadBooks() async {
        isLoading = true
        do {
            let sdBooks = try databaseService.fetchBooks()
            self.books = sdBooks.map { $0.domainModel }
            
            let sdFolders = try databaseService.fetchFolders()
            self.folders = sdFolders.map { folder in
                Folder(
                    id: folder.id,
                    name: folder.name,
                    createdAt: folder.createdAt,
                    sortOrder: folder.sortOrder,
                    bookCount: folder.books.count
                )
            }
        } catch {
            Log.database.error("Failed to load books: \(error.localizedDescription)")
        }
        isLoading = false
    }

    // MARK: - Folder Management
    
    func createFolder(name: String) async {
        do {
            _ = try databaseService.createFolder(name: name)
            await loadBooks()
        } catch {
            errorMessage = "Ошибка создания папки: \(error.localizedDescription)"
        }
    }
    
    func deleteFolder(_ folder: Folder) async {
        do {
            try databaseService.deleteFolder(id: folder.id)
            await loadBooks()
        } catch {
            errorMessage = "Ошибка удаления папки: \(error.localizedDescription)"
        }
    }
    
    func renameFolder(_ folder: Folder, newName: String) async {
        do {
            try await databaseService.renameFolder(id: folder.id, newName: newName)
            await loadBooks()
        } catch {
            errorMessage = "Ошибка переименования папки: \(error.localizedDescription)"
        }
    }
    
    func moveBook(_ book: Book, to folder: Folder?) async {
        do {
            try await databaseService.moveBookToFolder(bookId: book.id, folderId: folder?.id)
            await loadBooks()
        } catch {
            errorMessage = "Ошибка перемещения книги: \(error.localizedDescription)"
        }
    }
    
    func moveFolder(from source: IndexSet, to destination: Int) {
        var updatedFolders = folders
        updatedFolders.move(fromOffsets: source, toOffset: destination)
        
        // Optimistic update
        folders = updatedFolders
        
        // Prepare persistence update
        var updates: [UUID: Int] = [:]
        for (index, folder) in updatedFolders.enumerated() {
            updates[folder.id] = index
        }
        
        Task {
            do {
                try await databaseService.updateFolderOrder(orders: updates)
                await loadBooks() // Refresh to confirm
            } catch {
                errorMessage = "Ошибка сортировки папок: \(error.localizedDescription)"
                await loadBooks() // Revert on failure
            }
        }
    }
    
    // MARK: - Metadata Editing
    
    func updateMetadata(for book: Book, title: String, author: String) async {
        do {
            try await databaseService.updateBookMetadata(bookId: book.id, title: title, author: author)
            await loadBooks()
        } catch {
            errorMessage = "Ошибка обновления метаданных: \(error.localizedDescription)"
        }
    }
    
    func updateCover(for book: Book, image: UIImage) async {
        guard let data = image.jpegData(compressionQuality: 0.8) else { return }
        
        let coverUrl = book.coverUrl
        do {
            try data.write(to: coverUrl)
            
            // Clear cache
            coverCache.removeObject(forKey: book.fileName as NSString)
            
            // Trigger UI update by refreshing books (optional, but good for consistency)
            await loadBooks()
        } catch {
            errorMessage = "Ошибка сохранения обложки: \(error.localizedDescription)"
        }
    }

    
    func deleteBook(_ book: Book) {
        do {
            try FileManager.default.removeItem(at: book.url)
            try? FileManager.default.removeItem(at: book.coverUrl)
            
            // Remove cache
            try? FileManager.default.removeItem(at: getCachedContentURL(for: book))
            
            coverCache.removeObject(forKey: book.fileName as NSString)
            
            books.removeAll { $0.id == book.id }
            databaseService.deleteBook(id: book.id)
        } catch {
            errorMessage = "Ошибка при удалении: \(error.localizedDescription)"
        }
    }
    
    func saveProgress(for bookId: UUID, position: Int, total: Int? = nil) {
        if let index = books.firstIndex(where: { $0.id == bookId }) {
            books[index].lastReadPosition = position
            books[index].lastReadDate = Date()
            
            if let total = total, total > 0 {
                books[index].totalParagraphs = total
            }
        }
        
        pendingSave = (bookId, position, total)
        saveTask?.cancel()
        
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1 * 1_000_000_000)
            if !Task.isCancelled {
                await self?.databaseService.updateProgress(bookId: bookId, position: position, total: total)
                await MainActor.run {
                    self?.pendingSave = nil
                }
            }
        }
    }
    
    func forceSave() {
        saveTask?.cancel()
        
        guard let pending = pendingSave else { return }
        pendingSave = nil
        
        // Use synchronous save for force save (e.g. on disappear) to be more robust
        databaseService.updateProgressSync(bookId: pending.bookId, position: pending.position, total: pending.total)
    }
    
    func getProgress(for bookId: UUID) -> Int {
        return books.first(where: { $0.id == bookId })?.lastReadPosition ?? 0
    }
    
    func loadContent(for book: Book) async -> BookContent? {
        let cacheURL = getCachedContentURL(for: book)
        
        // A. Try fast JSON load
        if let data = try? Data(contentsOf: cacheURL),
           let content = try? JSONDecoder().decode(BookContent.self, from: data) {
            Log.general.info("Fast loaded from JSON cache")
            return content
        }
        
        // B. Fallback to parsing original
        Log.general.warning("Cache missing, parsing original file...")
        guard let parser = ParserFactory.parser(for: book.url),
              let (_, content) = parser.parse(at: book.url) else {
            return nil
        }
        
        // Restore cache for next time
        try? saveToCache(content: content, for: book)
        
        return content
    }
    
    @MainActor
    func loadCover(for book: Book) -> UIImage? {
        let key = book.fileName as NSString
        if let cached = coverCache.object(forKey: key) { return cached }
        
        let coverURL = book.coverUrl
        // Use downsampling for memory efficiency
        if let image = downsampledImage(at: coverURL, targetWidth: 200) {
            coverCache.setObject(image, forKey: key)
            return image
        }
        
        return nil
    }
    
    func preloadCovers(for books: [Book], limit: Int = 20) async {
        let booksToPreload = Array(books.prefix(limit))
        
        for book in booksToPreload {
            let key = book.fileName as NSString
            let coverURL = book.coverUrl
            
            if coverCache.object(forKey: key) != nil {
                continue
            }
            
            if let image = downsampledImage(at: coverURL, targetWidth: 200) {
                coverCache.setObject(image, forKey: key)
            }
        }
    }
    
    
    
    /// Downsample image to target width while preserving aspect ratio.
    /// This reduces memory footprint significantly for large cover images.
    private func downsampledImage(at url: URL, targetWidth: CGFloat) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options as CFDictionary) else {
            return nil
        }
        
        let downsampleOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: targetWidth * 3
        ]
        
        guard let downsampledImage = CGImageSourceCreateThumbnailAtIndex(source, 0, downsampleOptions as CFDictionary) else {
            if let data = try? Data(contentsOf: url) {
                return UIImage(data: data)
            }
            return nil
        }
        
        return UIImage(cgImage: downsampledImage)
    }
}
