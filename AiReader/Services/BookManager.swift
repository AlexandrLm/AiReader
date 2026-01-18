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
    @Published var isLoading: Bool = false
    @Published var errorMessage: String? = nil
    
    private let documentsDirectory: URL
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
        
        let paths = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
        documentsDirectory = paths[0]
        
        let booksDir = documentsDirectory.appendingPathComponent("Books")
        try? FileManager.default.createDirectory(at: booksDir, withIntermediateDirectories: true)
        
        let coversDir = documentsDirectory.appendingPathComponent("Covers")
        try? FileManager.default.createDirectory(at: coversDir, withIntermediateDirectories: true)
        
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
        
        let destinationURL = documentsDirectory.appendingPathComponent("Books").appendingPathComponent(fileName)
        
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
            // We run this in a detached task to allow blocking for semaphore
            // Use weak self only if we need other properties, but here we just need databaseService.
            // However, loadBooks() at the end requires self.
            try await Task.detached(priority: .userInitiated) { [weak self] in
                let streamParser = FB2Parser()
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
        let cacheDir = documentsDirectory.appendingPathComponent("BookCache")
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        return cacheDir.appendingPathComponent("\(book.id.uuidString).json")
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
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let coverName = (fileName as NSString).deletingPathExtension + ".jpg"
        let coverUrl = docs.appendingPathComponent("Covers").appendingPathComponent(coverName)
        try? data.write(to: coverUrl)
    }
    
    func loadBooks() async {
        isLoading = true
        do {
            let sdBooks = try databaseService.fetchBooks()
            self.books = sdBooks.map { $0.domainModel }
        } catch {
            Log.database.error("Failed to load books: \(error.localizedDescription)")
        }
        isLoading = false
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
        
        let fallback = generateFallbackCover(for: book)
        coverCache.setObject(fallback, forKey: key)
        return fallback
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
    
    
    private func generateFallbackCover(for book: Book) -> UIImage {
        let width: CGFloat = 200
        let height = width * 1.5 
        let size = CGSize(width: width, height: height)
        let renderer = UIGraphicsImageRenderer(size: size)
        
        return renderer.image { context in
            let ctx = context.cgContext
            
            let stableHash = book.title.utf8.reduce(0) { $0 + Int($1) }
            let index = stableHash % 6
            
            let colors: [CGColor]
            switch index {
            case 0: colors = [UIColor.systemBlue.cgColor, UIColor.systemPurple.cgColor]
            case 1: colors = [UIColor.systemGreen.cgColor, UIColor.systemTeal.cgColor]
            case 2: colors = [UIColor.systemOrange.cgColor, UIColor.systemRed.cgColor]
            case 3: colors = [UIColor.systemPink.cgColor, UIColor.systemPurple.cgColor]
            case 4: colors = [UIColor.systemCyan.cgColor, UIColor.systemBlue.cgColor]
            default: colors = [UIColor.systemMint.cgColor, UIColor.systemGreen.cgColor]
            }
            
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: [0, 1]) {
                ctx.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: 0, y: height),
                    options: []
                )
            }
            
            let letter = book.title.prefix(1).uppercased()
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: width * 0.4, weight: .bold),
                .foregroundColor: UIColor.white.withAlphaComponent(0.9)
            ]
            
            let string = NSAttributedString(string: letter, attributes: attributes)
            let textSize = string.size()
            let textRect = CGRect(
                x: (width - textSize.width) / 2,
                y: (height - textSize.height) / 2,
                width: textSize.width,
                height: textSize.height
            )
            
            string.draw(in: textRect)
            
            ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.2).cgColor)
            ctx.setLineWidth(1)
            ctx.stroke(CGRect(origin: .zero, size: size))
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
