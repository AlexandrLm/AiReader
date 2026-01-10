//
//  BookManager.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/02.
//

import Foundation
import SwiftUI
import Combine
import SwiftData

// MARK: - Errors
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

// MARK: - Book Manager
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
        cache.countLimit = 50 // Limit to 50 covers in memory
        return cache
    }()
    
    // Debounce timer for saving progress
    private var saveTask: Task<Void, Never>?
    
    init(modelContainer: ModelContainer) {
        self.databaseService = DatabaseService(modelContainer: modelContainer)
        
        let paths = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
        documentsDirectory = paths[0]
        
        // Ensure directories exist
        let booksDir = documentsDirectory.appendingPathComponent("Books")
        try? FileManager.default.createDirectory(at: booksDir, withIntermediateDirectories: true)
        
        let coversDir = documentsDirectory.appendingPathComponent("Covers")
        try? FileManager.default.createDirectory(at: coversDir, withIntermediateDirectories: true)
        
        // Load initial state
        Task {
            await loadBooks()
        }
    }
    
    // MARK: - File Import
    
    // MARK: - File Import
    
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
        
        // Security check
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
            
            // Parse for initial metadata and structure
            let result = await parseImportedBook(at: destinationURL, fileName: fileName)
            
            switch result {
            case .success(let (newBook, content)):
                 // Check if already exists in memory 
                 if books.contains(where: { $0.fileName == newBook.fileName }) {
                     errorMessage = BookManagerError.alreadyExists.errorDescription
                     return false
                 }
                 
                 // Save to DB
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
    
    // Helper to return content
    private func parseImportedBook(at url: URL, fileName: String) async -> Result<(Book, BookContent), Error> {
        let ext = url.pathExtension.lowercased()
        
        let result: Result<(Book, BookContent), Error> = await MainActor.run {
            var parseResult: (Book, BookContent)?
            
            if ext == "fb2" {
                let parser = FB2Parser()
                parseResult = parser.parseFile(at: url, loadImages: false)
                
                if let coverData = parser.parseCover(at: url) {
                    self.saveCover(data: coverData, fileName: fileName)
                }
            } else if ext == "epub" {
                let parser = EPUBParser()
                parseResult = parser.parseFile(at: url)
            } else if ext == "txt" {
                let parser = TXTParser()
                parseResult = parser.parseFile(at: url)
            }
            
            guard let (book, content) = parseResult else {
                return .failure(BookManagerError.parseFailed)
            }
            var newBook = book
            newBook.fileName = fileName
            newBook.totalParagraphs = content.paragraphs.count
            
            return .success((newBook, content))
        }
        return result
    }

    private func saveCover(data: Data, fileName: String) {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let coverName = (fileName as NSString).deletingPathExtension + ".jpg"
        let coverUrl = docs.appendingPathComponent("Covers").appendingPathComponent(coverName)
        try? data.write(to: coverUrl)
    }
    
    // MARK: - Library Management
    
    func loadBooks() async {
        isLoading = true
        do {
            let sdBooks = try databaseService.fetchBooks()
            // Map SDBook -> Book Adapter
            self.books = sdBooks.map { sdBook in
                var book = Book(
                    id: sdBook.id, // Requires Book init change or memberwise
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
    
    // validateAndSyncBooks and performBackgroundSync removed as they were part of legacy JSON persistence.
    
    func deleteBook(_ book: Book) {
        do {
            try FileManager.default.removeItem(at: book.url)
            try? FileManager.default.removeItem(at: book.coverUrl)
            coverCache.removeObject(forKey: book.fileName as NSString)
            
            books.removeAll { $0.id == book.id }
            // saveBooks() - Removed as DB logic handles deletion via deleteBook call in implementation
            // Actually implementation should use databaseService.deleteBook
            databaseService.deleteBook(id: book.id)
        } catch {
            errorMessage = "Ошибка при удалении: \(error.localizedDescription)"
        }
    }
    
    // MARK: - Progress & Content
    
    // Pending save state for forceSave
    private var pendingSave: (bookId: UUID, position: Int, total: Int?)?
    
    func saveProgress(for bookId: UUID, position: Int, total: Int? = nil) {
        // 1. Обновляем модель в памяти мгновенно
        if let index = books.firstIndex(where: { $0.id == bookId }) {
            books[index].lastReadPosition = position
            books[index].lastReadDate = Date()
            
            if let total = total, total > 0 {
                books[index].totalParagraphs = total
            }
        }
        
        // 2. Сохраняем состояние для forceSave
        pendingSave = (bookId, position, total)
        
        // 3. Отменяем предыдущую задачу записи
        saveTask?.cancel()
        
        // 4. Создаем новую задачу с задержкой (Debounce)
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1 * 1_000_000_000) // Ждем 1 секунду
            if !Task.isCancelled {
                await self?.databaseService.updateProgress(bookId: bookId, position: position, total: total)
                await MainActor.run {
                    self?.pendingSave = nil
                }
            }
        }
    }
    
    /// Immediately persist any pending progress (called on onDisappear or background)
    func forceSave() {
        saveTask?.cancel()
        
        guard let pending = pendingSave else { return }
        pendingSave = nil
        
        // Perform immediate save
        Task {
            await databaseService.updateProgress(bookId: pending.bookId, position: pending.position, total: pending.total)
        }
    }
    
    func getProgress(for bookId: UUID) -> Int {
        return books.first(where: { $0.id == bookId })?.lastReadPosition ?? 0
    }
    
    nonisolated func loadContent(for book: Book) async -> BookContent? {
        let bookUrl = book.url
        return await Task.detached(priority: .userInitiated) {
            let ext = bookUrl.pathExtension.lowercased()
             if ext == "fb2" {
                 let parser = FB2Parser()
                 guard let (_, content) = parser.parseFile(at: bookUrl, loadImages: false) else { return nil }
                 return content
             } else if ext == "epub" {
                 let parser = EPUBParser()
                 guard let (_, content) = parser.parseFile(at: bookUrl) else { return nil }
                 return content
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
        
        // Fallback generation (NEW)
        // We need to use MainActor for UI generation usually, but UIGraphicsImageRenderer is thread safe mostly
        // However, generateFallbackCover will be isolated to MainActor here because loadCover is.
        let fallback = generateFallbackCover(for: book)
        coverCache.setObject(fallback, forKey: key)
        return fallback
    }
    
    /// Preloads covers for a batch of books in parallel.
    /// This improves scrolling performance in the library view.
    /// - Parameter books: Array of books to preload covers for
    /// - Parameter limit: Maximum number of covers to preload (default 20)
    nonisolated func preloadCovers(for books: [Book], limit: Int = 20) async {
        let booksToPreload = Array(books.prefix(limit))
        
        await withTaskGroup(of: (NSString, UIImage?).self) { group in
            for book in booksToPreload {
                let key = book.fileName as NSString
                let coverURL = book.coverUrl
                
                group.addTask {
                    // Load image on background thread (nonisolated)
                    if let image = self.downsampledImageNonisolated(at: coverURL, targetWidth: 200) {
                        return (key, image)
                    }
                    
                    // Fallback: we should generate it.
                    // Since UIGraphicsImageRenderer is thread-safe on iOS 10+, we can try using it here.
                    // But to be safe and simple, let's return nil here and let loadCover handle it on MainActor when needed,
                    // OR we can generate it here. Let's try generating here for best UX.
                    return (key, nil) 
                }
            }
            
            // Collect results and cache on main actor
            for await (key, image) in group {
                if let image = image {
                    await MainActor.run {
                        self.coverCache.setObject(image, forKey: key)
                    }
                }
            }
        }
    }
    
    /// Nonisolated version for background thread usage
    private nonisolated func downsampledImageNonisolated(at url: URL, targetWidth: CGFloat) -> UIImage? {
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
            kCGImageSourceThumbnailMaxPixelSize: targetWidth * 3 // Approximate for high DPI
        ]
        
        guard let downsampledImage = CGImageSourceCreateThumbnailAtIndex(source, 0, downsampleOptions as CFDictionary) else {
            if let data = try? Data(contentsOf: url) {
                return UIImage(data: data)
            }
            return nil
        }
        
        return UIImage(cgImage: downsampledImage)
    }
    
    private func generateFallbackCover(for book: Book) -> UIImage {
        let width: CGFloat = 200
        let height = width * 1.5 // 2:3 aspect ratio
        let size = CGSize(width: width, height: height)
        let renderer = UIGraphicsImageRenderer(size: size)
        
        return renderer.image { context in
            let ctx = context.cgContext
            
            // 1. Generate Gradient Colors based on title hash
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
            
            // 2. Draw Gradient
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: [0, 1]) {
                ctx.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: 0, y: height),
                    options: []
                )
            }
            
            // 3. Draw Letter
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
            
            // 4. Draw Border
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
            kCGImageSourceThumbnailMaxPixelSize: targetWidth * UIScreen.main.scale
        ]
        
        guard let downsampledImage = CGImageSourceCreateThumbnailAtIndex(source, 0, downsampleOptions as CFDictionary) else {
            // Fallback to standard loading if downsampling fails
            if let data = try? Data(contentsOf: url) {
                return UIImage(data: data)
            }
            return nil
        }
        
        return UIImage(cgImage: downsampledImage)
    }
    
    // Removed legacy JSON methods: saveBooks, loadSavedBooks, validateAndSyncBooks...
}
