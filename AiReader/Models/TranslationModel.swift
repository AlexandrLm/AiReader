//
//  TranslationModel.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import Foundation
import SwiftData

@Model
class Translation {
    var id: UUID = UUID()
    var bookId: UUID
    var paragraphId: UUID
    var text: String
    var createdAt: Date = Date()
    
    @Relationship(inverse: \SDParagraph.translation) var paragraph: SDParagraph?
    
    init(id: UUID = UUID(), bookId: UUID, paragraphId: UUID, text: String) {
        self.id = id
        self.bookId = bookId
        self.paragraphId = paragraphId
        self.text = text
    }
}
