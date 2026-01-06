//
//  DomainModels.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import Foundation

// MARK: - Book Model
struct Book: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var title: String
    var author: String
    var fileName: String // Название файла вместо полного пути
    var lastReadPosition: Int = 0 // Индекс последнего прочитанного абзаца
    var lastReadDate: Date? // Дата последнего чтения
    var totalParagraphs: Int = 0 // Общее количество абзацев для расчета прогресса
    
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
    
    var progress: Double {
        guard totalParagraphs > 0 else { return 0 }
        return Double(lastReadPosition) / Double(totalParagraphs)
    }
    
    var isFinished: Bool {
        return progress > 0.95 // Считаем прочитанной, если больше 95%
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
enum ParagraphType: String, Codable, Sendable {
    case text = "text"
    case header = "header"
    case subtitle = "subtitle"
}

// MARK: - Paragraph Model
struct Paragraph: Identifiable, Codable, Sendable {
    var id: UUID
    var type: ParagraphType
    var content: String
    
    // Инициализатор, который можно использовать при парсинге (создает временный ID)
    // Важно: этот ID будет заменен на стабильный в FB2Parser
    init(type: ParagraphType, content: String) {
        self.id = UUID()
        self.type = type
        self.content = content
    }
    
    // Фабричный метод для создания стабильного ID на основе содержимого и индекса
    static func createId(index: Int, content: String) -> UUID {
        // 1. Используем стабильный алгоритм хеширования (DJB2)
        // hashValue использовать нельзя, он рандомизируется при каждом запуске App
        var hash: UInt64 = 5381
        
        // Хешируем контент
        for byte in content.utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        
        // Хешируем индекс для уникальности одинаковых фраз
        hash = ((hash << 5) &+ hash) &+ UInt64(index)
        
        // 2. Конвертируем UInt64 хеш в UUID
        // Заполняем первые 8 байт хешем, остальные - нулями или производными
        let byte1 = UInt8((hash >> 56) & 0xFF)
        let byte2 = UInt8((hash >> 48) & 0xFF)
        let byte3 = UInt8((hash >> 40) & 0xFF)
        let byte4 = UInt8((hash >> 32) & 0xFF)
        let byte5 = UInt8((hash >> 24) & 0xFF)
        let byte6 = UInt8((hash >> 16) & 0xFF)
        let byte7 = UInt8((hash >> 8) & 0xFF)
        let byte8 = UInt8(hash & 0xFF)
        
        // Для оставшихся байтов используем инверсию, чтобы заполнить UUID
        let invHash = ~hash
        let byte9 = UInt8((invHash >> 56) & 0xFF)
        let byte10 = UInt8((invHash >> 48) & 0xFF)
        let byte11 = UInt8((invHash >> 40) & 0xFF)
        let byte12 = UInt8((invHash >> 32) & 0xFF)
        let byte13 = UInt8((invHash >> 24) & 0xFF)
        let byte14 = UInt8((invHash >> 16) & 0xFF)
        let byte15 = UInt8((invHash >> 8) & 0xFF)
        let byte16 = UInt8(invHash & 0xFF)
        
        return UUID(uuid: (
            byte1, byte2, byte3, byte4, byte5, byte6, byte7, byte8,
            byte9, byte10, byte11, byte12, byte13, byte14, byte15, byte16
        ))
    }
    
    // Метод для обновления ID на стабильный
    func withStableId(index: Int) -> Paragraph {
        return Paragraph(
            id: Paragraph.createId(index: index, content: self.content),
            type: self.type,
            content: self.content
        )
    }
    
    // Частный инициализатор для создания с конкретным ID
    private init(id: UUID, type: ParagraphType, content: String) {
        self.id = id
        self.type = type
        self.content = content
    }
}

// MARK: - Chapter Model
struct Chapter: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var title: String
    var startIndex: Int // Index of the header paragraph in the paragraphs array
}

// MARK: - Book Content Model
struct BookContent: Identifiable, Codable, Sendable {
    var id = UUID()
    var paragraphs: [Paragraph]
    var chapters: [Chapter] = []
    
    // Возвращаем полный текст для отображения
    var fullText: String {
        return paragraphs.map { $0.content }.joined(separator: "\n\n")
    }
    
    // Возвращаем только текстовые параграфы для старого режима
    var textOnly: [String] {
        return paragraphs.filter { $0.type == .text || $0.type == .subtitle }.map { $0.content }
    }
}
