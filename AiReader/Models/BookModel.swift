//
//  BookModel.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/02.
//

import Foundation
import SwiftUI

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

// MARK: - Paragraph Types
enum ParagraphType: String, Codable {
    case text = "text"
    case header = "header"
    case subtitle = "subtitle"
}

// MARK: - Paragraph Model
struct Paragraph: Identifiable, Codable {
    var id = UUID()
    var type: ParagraphType
    var content: String
}

// MARK: - Book Content Model
struct BookContent: Identifiable, Codable {
    var id = UUID()
    var paragraphs: [Paragraph]
    
    // Возвращаем полный текст для отображения
    var fullText: String {
        return paragraphs.map { $0.content }.joined(separator: "\n\n")
    }
    
    // Возвращаем только текстовые параграфы для старого режима
    var textOnly: [String] {
        return paragraphs.filter { $0.type == .text || $0.type == .subtitle }.map { $0.content }
    }
}

// MARK: - Reader Theme (Modern Apple Style)
enum ReaderTheme: String, CaseIterable, Identifiable {
    case system, white, paper, dark
    
    var id: String { rawValue }
    
    var backgroundColor: Color {
        switch self {
        case .system: return Color(uiColor: .systemBackground)
        case .white: return Color.white
        case .paper: return Color(red: 0.98, green: 0.96, blue: 0.93) // Теплый бежевый
        case .dark: return Color(red: 0.11, green: 0.11, blue: 0.12) // Мягкий черный
        }
    }
    
    var textColor: Color {
        switch self {
        case .system: return Color(uiColor: .label)
        case .white, .paper: return Color(red: 0.1, green: 0.1, blue: 0.1)
        case .dark: return Color(red: 0.9, green: 0.9, blue: 0.9)
        }
    }
    
    var iconName: String {
        switch self {
        case .system: return "iphone"
        case .white: return "circle.fill"
        case .paper: return "doc.fill"
        case .dark: return "moon.fill"
        }
    }
}

// MARK: - Cover Gradient Generator
struct CoverGradient {
    static func generate(for book: Book) -> (start: Color, end: Color) {
        // Используем стабильный алгоритм хеширования на основе UTF-8 байтов
        let stableHash = book.title.utf8.reduce(0) { $0 + Int($1) }
        let index = stableHash % 6
        
        // Возвращаем градиент в зависимости от индекса
        switch index {
        case 0:
            return (Color.blue.opacity(0.6), Color.purple.opacity(0.6))
        case 1:
            return (Color.green.opacity(0.6), Color.teal.opacity(0.6))
        case 2:
            return (Color.orange.opacity(0.6), Color.red.opacity(0.6))
        case 3:
            return (Color.pink.opacity(0.6), Color.purple.opacity(0.6))
        case 4:
            return (Color.cyan.opacity(0.6), Color.blue.opacity(0.6))
        default:
            return (Color.mint.opacity(0.6), Color.green.opacity(0.6))
        }
    }
}

// MARK: - Library State
struct LibraryState {
    var books: [Book] = []
    var isLoading: Bool = false
    var errorMessage: String? = nil
}