//
//  BookModel.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/02.
//

import Foundation

// MARK: - Book Model
struct Book: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var author: String
    var fileName: String // Название файла вместо полного пути
    var lastReadPosition: Int = 0 // Индекс последнего прочитанного абзаца
    var lastReadDate: Date? // Дата последнего чтения
    
    // Вычисляемое свойство для полного пути к файлу
    var url: URL {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documentsDirectory
            .appendingPathComponent("Books")
            .appendingPathComponent(fileName)
    }
    
    // Вычисляемое свойство для пути к обложке
    var coverUrl: URL {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let fileNameWithoutExtension = (fileName as NSString).deletingPathExtension
        return documentsDirectory
            .appendingPathComponent("Covers")
            .appendingPathComponent(fileNameWithoutExtension + ".jpg")
    }
    
    // Hashable conformance
    static func == (lhs: Book, rhs: Book) -> Bool {
        lhs.id == rhs.id
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

// MARK: - Book Content Model
struct BookContent: Identifiable {
    var id = UUID()
    var paragraphs: [String] // Упростим: пока просто массив строк текста
    
    // Возвращаем полный текст для отображения
    var fullText: String {
        return paragraphs.joined(separator: "\n\n")
    }
}

// MARK: - Library State
struct LibraryState {
    var books: [Book] = []
    var isLoading: Bool = false
    var errorMessage: String? = nil
}