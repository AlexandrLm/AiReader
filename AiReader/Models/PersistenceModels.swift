//
//  PersistenceModels.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import Foundation
import SwiftData

// MARK: - SwiftData Models

@Model
final class SDBook {
    @Attribute(.unique) var id: UUID
    var title: String
    var author: String
    var fileName: String // Unique identifier for file-based operations
    
    // Metadata
    var importDate: Date
    var lastReadDate: Date
    var lastReadPosition: Int // Index of paragraph
    var totalParagraphs: Int
    var isImported: Bool // True if content is fully parsed into DB
    
    // Relationships
    @Relationship(deleteRule: .cascade) var chapters: [SDChapter] = []
    @Relationship(deleteRule: .cascade) var paragraphs: [SDParagraph] = []
    
    // Initializer
    init(title: String, author: String, fileName: String) {
        self.id = UUID()
        self.title = title
        self.author = author
        self.fileName = fileName
        self.importDate = Date()
        self.lastReadDate = Date()
        self.lastReadPosition = 0
        self.totalParagraphs = 0
        self.isImported = false
    }
}

@Model
final class SDChapter {
    var title: String
    var startIndex: Int
    
    @Relationship(inverse: \SDBook.chapters) var book: SDBook?
    
    init(title: String, startIndex: Int) {
        self.title = title
        self.startIndex = startIndex
    }
}

// We need to store paragraph type. Model cannot use enum directly unless it's Codable, 
// allows String or Int. We use String for readability.
@Model
final class SDParagraph {
    @Attribute(.unique) var id: UUID
    var index: Int // Order in book
    var typeRaw: String // "text", "header", "subtitle"
    var content: String
    
    @Relationship(inverse: \SDBook.paragraphs) var book: SDBook?
    @Relationship(deleteRule: .cascade) var translation: Translation?
    
    init(index: Int, type: String, content: String, id: UUID = UUID()) {
        self.index = index
        self.typeRaw = type
        self.content = content
        self.id = id
    }
}
