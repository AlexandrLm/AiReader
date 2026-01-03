//
//  BookManager.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/02.
//

import Foundation
import SwiftUI
import Combine

// MARK: - Book Manager
class BookManager: ObservableObject {
    @Published var books: [Book] = []
    @Published var isLoading: Bool = false
    @Published var errorMessage: String? = nil
    
    private let documentsDirectory: URL
    private let parser = FB2Parser()
    
    // Кэш для обложек
    private let coverCache = NSCache<NSString, UIImage>()
    
    init() {
        // Получаем путь к папке Documents приложения
        let paths = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
        documentsDirectory = paths[0]
        
        // Создаем папку для книг, если её нет
        let booksDir = documentsDirectory.appendingPathComponent("Books")
        try? FileManager.default.createDirectory(at: booksDir, withIntermediateDirectories: true)
        
        // Создаем папку для обложек, если её нет
        let coversDir = documentsDirectory.appendingPathComponent("Covers")
        try? FileManager.default.createDirectory(at: coversDir, withIntermediateDirectories: true)
        
        // Сначала пробуем загрузить сохраненные метаданные
        loadSavedBooks()
        
        // Запускаем синхронизацию в фоновом режиме, чтобы не блокировать UI
        Task {
            await validateAndSyncBooks()
        }
    }
    
    // MARK: - File Import
    
    func importBook(from sourceURL: URL) async -> Bool {
        guard sourceURL.startAccessingSecurityScopedResource() else {
            await MainActor.run { errorMessage = "Не удалось получить доступ к файлу" }
            return false
        }
        
        defer { sourceURL.stopAccessingSecurityScopedResource() }
        
        // Проверяем расширение
        guard sourceURL.pathExtension.lowercased() == "fb2" else {
            await MainActor.run { errorMessage = "Файл должен иметь расширение .fb2" }
            return false
        }
        
        // Проверяем размер файла (макс 50MB)
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: sourceURL.path)
            let fileSize = attributes[.size] as? UInt64 ?? 0
            if fileSize > 50 * 1024 * 1024 {
                await MainActor.run { errorMessage = "Файл слишком большой (макс 50MB)" }
                return false
            }
        } catch {
            await MainActor.run { errorMessage = "Не удалось проверить размер файла: \(error.localizedDescription)" }
            return false
        }
        
        // Копируем файл в папку Documents/Books
        let fileName = sourceURL.lastPathComponent
        let destinationURL = documentsDirectory
            .appendingPathComponent("Books")
            .appendingPathComponent(fileName)
        
        do {
            // Если файл уже существует, удаляем его
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            
            try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
            
            // Парсим метаданные (без изображений для экономии памяти)
            if let (book, _) = parser.parseFile(at: destinationURL, loadImages: false) {
                var newBook = book
                newBook.fileName = fileName
                
                // Парсим и сохраняем обложку отдельно
                if let coverData = parser.parseCover(at: destinationURL) {
                    let coverURL = newBook.coverUrl
                    try? coverData.write(to: coverURL)
                    // Очищаем кэш для этой книги
                    coverCache.removeObject(forKey: newBook.fileName as NSString)
                }
                
                // Добавляем в библиотеку (сравниваем по имени файла)
                if !books.contains(where: { $0.fileName == fileName }) {
                    await MainActor.run {
                        books.append(newBook)
                        saveBooks()
                    }
                    return true
                } else {
                    await MainActor.run { errorMessage = "Книга уже существует в библиотеке" }
                    return false
                }
            } else {
                await MainActor.run { errorMessage = "Не удалось распарсить файл FB2. Возможно, файл поврежден или имеет неподдерживаемую структуру." }
                // Удаляем неудачный файл
                try? FileManager.default.removeItem(at: destinationURL)
                return false
            }
        } catch {
            await MainActor.run { errorMessage = "Ошибка при копировании файла: \(error.localizedDescription)" }
            return false
        }
    }
    
    // MARK: - Library Management
    
    func loadBooks() {
        // МЕТОД БОЛЬШЕ НЕ ПАРСИТ ФАЙЛЫ - только валидирует существующие
        // Парсинг происходит только в importBook
        isLoading = false // Не нужно загружать, так как данные уже в JSON
    }
    
    private func validateAndSyncBooks() async {
        // Выполняем тяжелую работу на background thread
        await Task.detached(priority: .utility) {
            let booksDir = self.documentsDirectory.appendingPathComponent("Books")
            
            // Получаем список всех FB2 файлов в папке
            guard let enumerator = FileManager.default.enumerator(at: booksDir, includingPropertiesForKeys: [.isDirectoryKey]) else {
                return
            }
            
            var existingFileNames: Set<String> = []
            for case let fileURL as URL in enumerator {
                if fileURL.pathExtension.lowercased() == "fb2" {
                    existingFileNames.insert(fileURL.lastPathComponent)
                }
            }
            
            // 1. Удаляем записи, для которых нет файлов
            var updatedBooks = self.books
            updatedBooks.removeAll { book in
                let fileURL = book.url
                let exists = FileManager.default.fileExists(atPath: fileURL.path)
                if !exists {
                    print("Удаляем запись о книге \(book.title), файл не найден")
                    // Также удаляем обложку
                    try? FileManager.default.removeItem(at: book.coverUrl)
                    // Очищаем кэш
                    self.coverCache.removeObject(forKey: book.fileName as NSString)
                }
                return !exists
            }
            
            // 2. Добавляем новые файлы, для которых нет записей
            for fileName in existingFileNames {
                if !updatedBooks.contains(where: { $0.fileName == fileName }) {
                    let fileURL = booksDir.appendingPathComponent(fileName)
                    // Парсим только метаданные, без изображений
                    if let (book, _) = self.parser.parseFile(at: fileURL, loadImages: false) {
                        var newBook = book
                        newBook.fileName = fileName
                        updatedBooks.append(newBook)
                        
                        // Сохраняем обложку, если её еще нет
                        if !FileManager.default.fileExists(atPath: newBook.coverUrl.path) {
                            if let coverData = self.parser.parseCover(at: fileURL) {
                                try? coverData.write(to: newBook.coverUrl)
                            }
                        }
                        
                        print("Добавлена новая книга: \(book.title)")
                    }
                }
            }
            
            // Сортируем по названию
            updatedBooks.sort { $0.title < $1.title }
            
            // Обновляем UI на главном потоке
            await MainActor.run {
                self.books = updatedBooks
                self.saveBooks()
            }
        }.value
    }
    
    func deleteBook(_ book: Book) {
        do {
            // Удаляем файл книги
            try FileManager.default.removeItem(at: book.url)
            
            // Удаляем обложку
            try? FileManager.default.removeItem(at: book.coverUrl)
            
            // Очищаем кэш
            coverCache.removeObject(forKey: book.fileName as NSString)
            
            // Удаляем из массива
            books.removeAll { $0.id == book.id }
            saveBooks()
        } catch {
            errorMessage = "Ошибка при удалении книги: \(error.localizedDescription)"
        }
    }
    
    // MARK: - Progress Management
    
    func saveProgress(for bookId: UUID, position: Int) {
        if let index = books.firstIndex(where: { $0.id == bookId }) {
            books[index].lastReadPosition = position
            books[index].lastReadDate = Date()
            saveBooks()
        }
    }
    
    func getProgress(for bookId: UUID) -> Int {
        return books.first(where: { $0.id == bookId })?.lastReadPosition ?? 0
    }
    
    // MARK: - Persistence
    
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
        
        guard FileManager.default.fileExists(atPath: saveURL.path),
              let data = try? Data(contentsOf: saveURL) else {
            return
        }
        
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        
        if let decoded = try? decoder.decode([Book].self, from: data) {
            books = decoded
        }
    }
    
    // MARK: - Content Loading
    
    func loadContent(for book: Book) -> BookContent? {
        // Парсим без изображений для экономии памяти
        guard let (_, content) = parser.parseFile(at: book.url, loadImages: false) else {
            return nil
        }
        return content
    }
    
    // MARK: - Cover Loading
    
    func loadCover(for book: Book) -> UIImage? {
        let key = book.fileName as NSString
        
        // 1. Проверяем кэш
        if let cached = coverCache.object(forKey: key) {
            return cached
        }
        
        // 2. Читаем с диска
        let coverURL = book.coverUrl
        guard FileManager.default.fileExists(atPath: coverURL.path),
              let data = try? Data(contentsOf: coverURL),
              let image = UIImage(data: data) else {
            return nil
        }
        
        // 3. Сохраняем в кэш
        coverCache.setObject(image, forKey: key)
        
        return image
    }
}