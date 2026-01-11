import Foundation
import SwiftUI
import Combine
import SwiftData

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
        
        let ext = sourceURL.pathExtension.lowercased()
        guard ["fb2", "epub", "txt"].contains(ext) else {
            errorMessage = "Поддерживаются файлы .fb2, .epub, .txt"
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
            
            let result = await parseImportedBook(at: destinationURL, fileName: fileName)
            
            switch result {
            case .success(let (newBook, content)):
                 if books.contains(where: { $0.fileName == newBook.fileName }) {
                     errorMessage = BookManagerError.alreadyExists.errorDescription
                     return false
                 }
                 
                 do {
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
    
    private func parseImportedBook(at url: URL, fileName: String) async -> Result<(Book, BookContent), Error> {
        let ext = url.pathExtension.lowercased()
        
        // Parsing is heavy, ensure it runs off the MainActor
        let parseTask = Task.detached(priority: .userInitiated) { () -> Result<(Book, BookContent), Error> in
            do {
                var parseResult: (Book, BookContent)?
                
                if ext == "fb2" {
                    let parser = FB2Parser()
                    parseResult = parser.parseFile(at: url, loadImages: false)
                    
                    if let coverData = parser.parseCover(at: url) {
                        // Saving cover needs to be done on main thread or careful with file system?
                        // saveCover uses FileManager which is thread-safe.
                        // But we can just return the cover data and save it later?
                        // Or just call it here (safe).
                        // However, BookManager methods (saveCover) might be MainActor isolated.
                        // Let's check saveCover isolation. It is private, on BookManager (@MainActor).
                        // So we CANNOT call `self.saveCover` from detached task easily if we capture `self`.
                        // Better: Return the cover data from this task or handle saving separately.
                        // Ideally, we shouldn't access `self` inside this detached task to avoid actor isolation issues.
                        
                        // We will handle cover saving *after* this task returns, or just use a separate mechanism.
                        // Actually, let's keep it simple: Parse everything here, return content.
                        // For cover, we might need a workaround.
                        // Let's look at `saveCover`. It writes to disk.
                        // We can duplicate the simple write logic here or make `saveCover` nonisolated.
                        
                        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                        let coverName = (fileName as NSString).deletingPathExtension + ".jpg"
                        let coverUrl = docs.appendingPathComponent("Covers").appendingPathComponent(coverName)
                        try? coverData.write(to: coverUrl)
                    }
                } else if ext == "epub" {
                    let parser = EPUBParser()
                    // EPUBParser.parseFile is now async throws
                    return .success(try await parser.parseFile(at: url))
                } else if ext == "txt" {
                    let parser = TXTParser()
                    parseResult = parser.parseFile(at: url)
                }
                
                guard let (book, content) = parseResult else {
                    return .failure(BookManagerError.parseFailed)
                }
                return .success((book, content))
                
            } catch {
                return .failure(error)
            }
        }
        
        let result = await parseTask.value
        
        switch result {
        case .success(let (book, content)):
            var newBook = book
            newBook.fileName = fileName
            newBook.totalParagraphs = content.paragraphs.count
            return .success((newBook, content))
        case .failure(let error):
            return .failure(error)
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
            self.books = sdBooks.map { sdBook in
                var book = Book(
                    id: sdBook.id,
                    title: sdBook.title,
                    author: sdBook.author,
                    fileName: sdBook.fileName
                )
                book.lastReadPosition = sdBook.lastReadPosition
                book.lastReadDate = sdBook.lastReadDate
                book.totalParagraphs = sdBook.totalParagraphs
                return book
            }
        } catch {
            print("Failed to load books: \(error)")
        }
        isLoading = false
    }
    
    func deleteBook(_ book: Book) {
        do {
            try FileManager.default.removeItem(at: book.url)
            try? FileManager.default.removeItem(at: book.coverUrl)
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
        
        Task {
            await databaseService.updateProgress(bookId: pending.bookId, position: pending.position, total: pending.total)
        }
    }
    
    func getProgress(for bookId: UUID) -> Int {
        return books.first(where: { $0.id == bookId })?.lastReadPosition ?? 0
    }
    
    func loadContent(for book: Book) async -> BookContent? {
        let bookUrl = book.url
        let ext = bookUrl.pathExtension.lowercased()
        
        // Offload loading to background thread
        return await Task.detached(priority: .userInitiated) {
            if ext == "fb2" {
                let parser = FB2Parser()
                guard let (_, content) = parser.parseFile(at: bookUrl, loadImages: false) else { return nil }
                return content
            } else if ext == "epub" {
                let parser = EPUBParser()
                // Handle new throwing async API
                return try? await parser.parseFile(at: bookUrl).1
            } else if ext == "txt" {
                let parser = TXTParser()
                guard let (_, content) = parser.parseFile(at: bookUrl) else { return nil }
                return content
            }
            return nil
        }.value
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
