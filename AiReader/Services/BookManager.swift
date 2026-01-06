//
//  BookManager.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/02.
//

import Foundation
import SwiftUI
import Combine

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
    // Cover cache - nonisolated to avoid MainActor isolation issues in Swift 6
    private nonisolated(unsafe) let coverCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 50 // Limit to 50 covers in memory
        return cache
    }()
    
    // Debounce timer for saving progress
    private var saveTask: Task<Void, Never>?
    
    init() {
        let paths = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
        documentsDirectory = paths[0]
        
        let booksDir = documentsDirectory.appendingPathComponent("Books")
        try? FileManager.default.createDirectory(at: booksDir, withIntermediateDirectories: true)
        
        let coversDir = documentsDirectory.appendingPathComponent("Covers")
        try? FileManager.default.createDirectory(at: coversDir, withIntermediateDirectories: true)
        
        loadSavedBooks()
        
        // Use Task.detached to avoid actor isolation issues
        Task.detached {
            await self.validateAndSyncBooks()
        }
    }
    
    // MARK: - File Import
    
    func importBook(from sourceURL: URL) async -> Bool {
        guard sourceURL.startAccessingSecurityScopedResource() else {
            errorMessage = "Не удалось получить доступ к файлу"
            return false
        }
        defer { sourceURL.stopAccessingSecurityScopedResource() }
        
        guard sourceURL.pathExtension.lowercased() == "fb2" else {
            errorMessage = "Файл должен иметь расширение .fb2"
            return false
        }
        
        let fileName = sourceURL.lastPathComponent
        let destinationURL = documentsDirectory.appendingPathComponent("Books").appendingPathComponent(fileName)
        
        do {
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
            
            // Use nonisolated result
            let result = await parseImportedBook(at: destinationURL, fileName: fileName)
            
            switch result {
            case .success(let newBook):
                 if !books.contains(where: { $0.fileName == fileName }) {
                     books.append(newBook)
                     saveBooks()
                     return true
                 } else {
                     errorMessage = BookManagerError.alreadyExists.errorDescription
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
    
    private func parseImportedBook(at url: URL, fileName: String) async -> Result<Book, Error> {
        let parser = FB2Parser()
        let result: Result<Book, Error> = await MainActor.run {
            guard let (book, content) = parser.parseFile(at: url, loadImages: false) else {
                return .failure(BookManagerError.parseFailed)
            }
            var newBook = book
            newBook.fileName = fileName
            // Ensure safe assignment
            newBook.totalParagraphs = content.paragraphs.count 
            
            if let coverData = parser.parseCover(at: url) {
                let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                let coverName = (fileName as NSString).deletingPathExtension + ".jpg"
                let coverUrl = docs.appendingPathComponent("Covers").appendingPathComponent(coverName)
                try? coverData.write(to: coverUrl)
            }
            return .success(newBook)
        }
        return result
    }
    
    // MARK: - Library Management
    
    func loadBooks() {
        isLoading = false
    }
    
    private func validateAndSyncBooks() async {
        let docsDir = self.documentsDirectory
        // Capture known filenames to identify what's new vs deleted
        let knownFileNames = Set(self.books.map { $0.fileName })
        
        let (foundFileNames, newBooks) = await performBackgroundSync(documentsDirectory: docsDir, knownFileNames: knownFileNames)
        
        // 1. Remove deleted books (those in our list but not found on disk)
        // We modify the live 'books' array in place to preserve any concurrent progress updates on existing books
        self.books.removeAll { !foundFileNames.contains($0.fileName) }
        
        // 2. Add new books
        if !newBooks.isEmpty {
            self.books.append(contentsOf: newBooks)
            self.books.sort { $0.title < $1.title }
        }
        
        // 3. Cleanup covers for deleted books
        let deletedFileNames = knownFileNames.subtracting(foundFileNames)
        for fileName in deletedFileNames {
            self.coverCache.removeObject(forKey: fileName as NSString)
            let coverName = (fileName as NSString).deletingPathExtension + ".jpg"
            let coverUrl = docsDir.appendingPathComponent("Covers").appendingPathComponent(coverName)
            try? FileManager.default.removeItem(at: coverUrl)
        }
        
        // 4. Save the final state
        self.saveBooks()
    }
    
    private func performBackgroundSync(documentsDirectory: URL, knownFileNames: Set<String>) async -> (Set<String>, [Book]) {
        // Wrap heavy work in detached task
        let result: (Set<String>, [Book]) = await Task.detached { [documentsDirectory, knownFileNames] in
            let booksDir = documentsDirectory.appendingPathComponent("Books")
            // Explicit type annotation to fix inference error
            var newBooks: [Book] = []
            
            // Use contentsOfDirectory which is thread-safe
            guard let files = try? FileManager.default.contentsOfDirectory(at: booksDir, includingPropertiesForKeys: nil) else {
                return (Set<String>(), [])
            }
            
            let fb2Files = files.filter { $0.pathExtension.lowercased() == "fb2" }
            let allFoundFileNames = Set(fb2Files.map { $0.lastPathComponent })
            
            // Filter to find only NEW files that we don't know about yet
            let newFiles = fb2Files.filter { !knownFileNames.contains($0.lastPathComponent) }
            
            for fileURL in newFiles {
                let fileName = fileURL.lastPathComponent
                
                let parseResult = await MainActor.run {
                    let parser = FB2Parser()
                    // Parse fully to get metadata and paragraph count
                    return parser.parseFile(at: fileURL, loadImages: false, metadataOnly: false)
                }
                
                if let (book, content) = parseResult {
                    var newBook = book
                    newBook.fileName = fileName
                    newBook.totalParagraphs = content.paragraphs.count
                    newBooks.append(newBook)
                    
                    // Handle cover extraction for new books
                    let coverName = (fileName as NSString).deletingPathExtension + ".jpg"
                    let coverUrl = documentsDirectory.appendingPathComponent("Covers").appendingPathComponent(coverName)
                    
                    if !FileManager.default.fileExists(atPath: coverUrl.path) {
                        let coverData = await MainActor.run {
                            let parser = FB2Parser()
                            return parser.parseCover(at: fileURL)
                        }
                        if let coverData {
                            try? coverData.write(to: coverUrl)
                        }
                    }
                }
            }
            
            return (allFoundFileNames, newBooks)
        }.value
        
        return result
    }
    
    func deleteBook(_ book: Book) {
        do {
            try FileManager.default.removeItem(at: book.url)
            try? FileManager.default.removeItem(at: book.coverUrl)
            coverCache.removeObject(forKey: book.fileName as NSString)
            
            books.removeAll { $0.id == book.id }
            saveBooks()
        } catch {
            errorMessage = "Ошибка при удалении: \(error.localizedDescription)"
        }
    }
    
    // MARK: - Progress & Content
    
    func saveProgress(for bookId: UUID, position: Int, total: Int? = nil) {
        // 1. Обновляем модель в памяти мгновенно
        if let index = books.firstIndex(where: { $0.id == bookId }) {
            books[index].lastReadPosition = position
            books[index].lastReadDate = Date()
            
            // Если пришло общее кол-во (например, при открытии книги), обновляем его
            if let total = total, total > 0 {
                books[index].totalParagraphs = total
            }
        }
        
        // 2. Отменяем предыдущую задачу записи
        saveTask?.cancel()
        
        // 3. Создаем новую задачу с задержкой (Debounce)
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1 * 1_000_000_000) // Ждем 1 секунду
            if !Task.isCancelled {
                // MainActor.run is required here
                await MainActor.run { [weak self] in
                    self?.saveBooks() // Пишем на диск только если пользователь остановился
                }
            }
        }
    }
    
    // Explicitly expose forceSave for external use (e.g., ReaderView onDisappear)
    func forceSave() {
        saveTask?.cancel()
        saveBooks()
    }
    
    func getProgress(for bookId: UUID) -> Int {
        return books.first(where: { $0.id == bookId })?.lastReadPosition ?? 0
    }
    
    nonisolated func loadContent(for book: Book) async -> BookContent? {
        // Run parser on MainActor if it is isolated, but this might block UI. 
        // ideally FB2Parser should be non-isolated. For now, to fix compilation:
        await MainActor.run {
            let parser = FB2Parser()
            guard let (_, content) = parser.parseFile(at: book.url, loadImages: false) else {
                return nil
            }
            return content
        }
    }
    
    @MainActor
    func loadCover(for book: Book) -> UIImage? {
        let key = book.fileName as NSString
        if let cached = coverCache.object(forKey: key) { return cached }
        
        let coverURL = book.coverUrl
        if let data = try? Data(contentsOf: coverURL), let image = UIImage(data: data) {
            coverCache.setObject(image, forKey: key)
            return image
        }
        return nil
    }
    
    private func saveBooks() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let encoded = try? encoder.encode(books) {
            let saveURL = documentsDirectory.appendingPathComponent("books.json")
            try? encoded.write(to: saveURL)
        }
    }
    
    private func loadSavedBooks() {
        let saveURL = documentsDirectory.appendingPathComponent("books.json")
        guard let data = try? Data(contentsOf: saveURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([Book].self, from: data) {
            books = decoded
        }
    }
}
