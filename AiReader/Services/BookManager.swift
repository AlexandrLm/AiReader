import Foundation
import SwiftUI
import RevenueCat
import Combine
import SwiftData
import os

@MainActor
protocol BookManaging {
    var books: [Book] { get }
    var folders: [Folder] { get }
    var isLoading: Bool { get }
    var errorMessage: String? { get }
    var isImportingExternal: Bool { get }
    
    func loadBooks() async
    func importBook(from sourceURL: URL) async -> Book?
    func loadContent(for book: Book) async -> BookContent?
    func loadCover(for book: Book) -> UIImage?
    func deleteBook(_ book: Book)
    func createFolder(name: String) async
    func deleteFolder(_ folder: Folder) async
    func renameFolder(_ folder: Folder, newName: String) async
    func moveBook(_ book: Book, to folder: Folder?) async
    func updateMetadata(for book: Book, title: String, author: String) async
    func saveProgress(for bookId: UUID, position: Int, total: Int?, paragraphId: UUID?)
    func forceSave()
    func importFileOrArchive(from sourceURL: URL) async -> [Book]
}

protocol SubscriptionManaging: AnyObject {
    var isProUser: Bool { get }
    var isLoading: Bool { get }
    var errorMessage: String? { get }
    var isPro: Bool { get }
    var offerings: Offerings? { get }
    var managementURL: URL? { get }
    
    func configure()
    func refreshCustomerInfo() async
    func fetchOfferings() async
    func purchase(package: Package) async throws
    func restorePurchases() async throws
}

@MainActor
@Observable
class BookManager: BookManaging {
    var books: [Book] = []
    var folders: [Folder] = []
    var isLoading: Bool = false
    var errorMessage: String? = nil
    
    /// Set to true while an import triggered from Share Sheet / Open In is in flight.
    /// Observe this in the root view to show a global loading overlay.
    var isImportingExternal: Bool = false
    
    let databaseService: DatabaseService
    private let importService: BookImportService
    let coverService: BookCoverService
    
    private let saveProgressSubject = PassthroughSubject<(bookId: UUID, position: Int, total: Int?, paragraphId: UUID?), Never>()
    private var cancellables = Set<AnyCancellable>()
    private var pendingSave: (bookId: UUID, position: Int, total: Int?, paragraphId: UUID?)?
    
    init(modelContainer: ModelContainer) {
        self.databaseService = DatabaseService(modelContainer: modelContainer)
        self.importService = BookImportService(databaseService: databaseService)
        self.coverService = BookCoverService()
        StorageService.ensureDirectoriesExist()
        setupDebounce()
        
        Task {
            await loadBooks()
        }
    }
    
    private func setupDebounce() {
        saveProgressSubject
            .debounce(for: .seconds(0.5), scheduler: RunLoop.main)
            .sink { [weak self] progress in
                guard let self = self else { return }
                Task {
                    await self.databaseService.updateProgress(bookId: progress.bookId, position: progress.position, total: progress.total, paragraphId: progress.paragraphId)
                    await MainActor.run {
                        self.pendingSave = nil
                    }
                }
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Import (delegates to BookImportService)
    
    func importBook(from sourceURL: URL) async -> Book? {
        do {
            let (newBook, content) = try await importService.importBook(
                from: sourceURL,
                existingBooks: books
            )
            
            // Save to cache and database
            try saveToCache(content: content, for: newBook)
            try await databaseService.saveBook(newBook, content: content)
            await loadBooks()
            return newBook
        } catch {
            Log.error("Book import failed: \(error.localizedDescription)", category: Log.general)
            errorMessage = (error as? AppError)?.localizedDescription ?? error.localizedDescription
            return nil
        }
    }
    
    // MARK: - Content Loading & Cache
    
    func loadContent(for book: Book) async -> BookContent? {
        let cacheURL = getCachedContentURL(for: book)
        
        // A. Try fast JSON load
        do {
            let data = try Data(contentsOf: cacheURL)
            let content = try JSONDecoder().decode(BookContent.self, from: data)
            Log.general.info("Fast loaded from JSON cache")
            return content
        } catch {
            Log.general.debug("JSON cache load failed (expected if first time): \(error.localizedDescription)")
        }
        
        // B. Fallback to parsing original
        Log.general.warning("Cache missing, parsing original file...")
        guard let parser = ParserFactory.parser(for: book.url),
              let (_, content) = parser.parse(at: book.url) else {
            return nil
        }
        
        // Restore cache for next time
        do {
            try saveToCache(content: content, for: book)
        } catch {
            Log.general.error("Failed to restore cache: \(error.localizedDescription)")
        }
        
        return content
    }
    
    private func getCachedContentURL(for book: Book) -> URL {
        StorageService.cachedContentURL(for: book.id)
    }
    
    private func saveToCache(content: BookContent, for book: Book) throws {
        let cacheURL = getCachedContentURL(for: book)
        let data = try JSONEncoder().encode(content)
        try data.write(to: cacheURL)
    }
    
    // MARK: - Cover (delegates to BookCoverService)
    
    func loadCover(for book: Book) -> UIImage? {
        coverService.loadCover(for: book)
    }
    
    func preloadCovers(for books: [Book], limit: Int = AppConfiguration.Performance.coverPreloadLimit) async {
        await coverService.preloadCovers(for: books, limit: limit)
    }
    
    func updateCover(for book: Book, image: UIImage) async {
        do {
            try coverService.updateCover(for: book, image: image)
            await loadBooks()
        } catch {
            Log.error("Failed to update cover: \(error.localizedDescription)", category: Log.general)
            errorMessage = AppError.coverSaveFailed(error).localizedDescription
        }
    }
    
    // MARK: - Book CRUD
    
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
    
    func deleteBook(_ book: Book) {
        do {
            try FileManager.default.removeItem(at: book.url)
            do {
                try FileManager.default.removeItem(at: book.coverUrl)
            } catch {
                Log.general.error("Failed to remove cover file: \(error.localizedDescription)")
            }
            do {
                try FileManager.default.removeItem(at: getCachedContentURL(for: book))
            } catch {
                Log.general.error("Failed to remove cached content: \(error.localizedDescription)")
            }
            
            coverService.clearCache(for: book)
            
            books.removeAll { $0.id == book.id }
            databaseService.deleteBook(id: book.id)
        } catch {
            Log.error("Failed to delete book: \(error.localizedDescription)", category: Log.general)
            errorMessage = AppError.deleteFailed(error).localizedDescription
        }
    }
    
    // MARK: - Folder Management
    
    func createFolder(name: String) async {
        do {
            _ = try databaseService.createFolder(name: name)
            await loadBooks()
        } catch {
            Log.error("Folder creation failed: \(error.localizedDescription)", category: Log.database)
            errorMessage = AppError.folderError("создания папки", error).localizedDescription
        }
    }
    
    func deleteFolder(_ folder: Folder) async {
        do {
            try databaseService.deleteFolder(id: folder.id)
            await loadBooks()
        } catch {
            Log.error("Folder deletion failed: \(error.localizedDescription)", category: Log.database)
            errorMessage = AppError.folderError("удаления папки", error).localizedDescription
        }
    }
    
    func renameFolder(_ folder: Folder, newName: String) async {
        do {
            try await databaseService.renameFolder(id: folder.id, newName: newName)
            await loadBooks()
        } catch {
            Log.error("Folder rename failed: \(error.localizedDescription)", category: Log.database)
            errorMessage = AppError.folderError("переименования папки", error).localizedDescription
        }
    }
    
    func moveBook(_ book: Book, to folder: Folder?) async {
        do {
            try await databaseService.moveBookToFolder(bookId: book.id, folderId: folder?.id)
            await loadBooks()
        } catch {
            Log.error("Moving book to folder failed: \(error.localizedDescription)", category: Log.database)
            errorMessage = AppError.folderError("перемещения книги", error).localizedDescription
        }
    }
    
    func moveFolder(from source: IndexSet, to destination: Int) {
        var updatedFolders = folders
        updatedFolders.move(fromOffsets: source, toOffset: destination)
        
        // Optimistic update
        folders = updatedFolders
        
        var updates: [UUID: Int] = [:]
        for (index, folder) in updatedFolders.enumerated() {
            updates[folder.id] = index
        }
        
        Task {
            do {
                try await databaseService.updateFolderOrder(orders: updates)
                await loadBooks()
            } catch {
                Log.error("Folder sort failed: \(error.localizedDescription)", category: Log.database)
                errorMessage = AppError.folderError("сортировки папок", error).localizedDescription
                await loadBooks()
            }
        }
    }
    
    // MARK: - Metadata
    
    func updateMetadata(for book: Book, title: String, author: String) async {
        do {
            try await databaseService.updateBookMetadata(bookId: book.id, title: title, author: author)
            await loadBooks()
        } catch {
            Log.error("Metadata update failed: \(error.localizedDescription)", category: Log.database)
            errorMessage = AppError.metadataUpdateFailed(error).localizedDescription
        }
    }
    
    // MARK: - Progress
    
    func saveProgress(for bookId: UUID, position: Int, total: Int? = nil, paragraphId: UUID? = nil) {
        if let index = books.firstIndex(where: { $0.id == bookId }) {
            books[index].lastReadPosition = position
            books[index].lastReadParagraphId = paragraphId
            books[index].lastReadDate = Date()
            
            if let total = total, total > 0 {
                books[index].totalParagraphs = total
            }
        }
        
        pendingSave = (bookId, position, total, paragraphId)
        saveProgressSubject.send((bookId: bookId, position: position, total: total, paragraphId: paragraphId))
    }
    
    func forceSave() {
        guard let pending = pendingSave else { return }
        pendingSave = nil
        
        databaseService.updateProgressSync(bookId: pending.bookId, position: pending.position, total: pending.total, paragraphId: pending.paragraphId)
    }
    
    func getProgress(for bookId: UUID) -> Int {
        return books.first(where: { $0.id == bookId })?.lastReadPosition ?? 0
    }
    
    // MARK: - Smart Import (Files & Archives)
    
    /// Unified import entry-point: handles single book files and ZIP archives.
    /// Returns the list of successfully imported books (1 for files, N for ZIPs).
    func importFileOrArchive(from sourceURL: URL) async -> [Book] {
        if sourceURL.pathExtension.lowercased() == "zip" {
            return await processZipArchive(at: sourceURL)
        } else {
            if let book = await importBook(from: sourceURL) {
                return [book]
            }
            return []
        }
    }
    
    /// Extracts a ZIP archive to a temp directory, imports all supported book
    /// files found inside, then cleans up the temp directory.
    private func processZipArchive(at zipURL: URL) async -> [Book] {
        let isSecurityScoped = zipURL.startAccessingSecurityScopedResource()
        defer { if isSecurityScoped { zipURL.stopAccessingSecurityScopedResource() } }
        
        // Each extraction gets its own temp directory to avoid collisions
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: tempDir)
        }
        
        guard ZipUtils.unzip(sourceURL: zipURL, destinationURL: tempDir) else {
            errorMessage = "Не удалось распаковать ZIP-архив"
            return []
        }
        
        var importedBooks: [Book] = []
        
        let enumerator = FileManager.default.enumerator(
            at: tempDir,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        )
        
        while let fileURL = enumerator?.nextObject() as? URL {
            // Skip macOS metadata files (e.g. __MACOSX/)
            guard !fileURL.path.contains("__MACOSX"),
                  ParserFactory.isSupported(fileURL) else { continue }
            
            if let book = await importBook(from: fileURL) {
                importedBooks.append(book)
            }
        }
        
        if importedBooks.isEmpty && errorMessage == nil {
            errorMessage = "ZIP не содержит поддерживаемых форматов (fb2, epub, txt)"
        }
        
        return importedBooks
    }
}
