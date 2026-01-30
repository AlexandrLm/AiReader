import Foundation
import SwiftData

@Model
final class SDSavedQuote {
    @Attribute(.unique) var id: UUID
    var bookId: UUID
    var bookTitle: String
    var author: String
    var text: String
    var date: Date
    var note: String?
    var themeRaw: String
    
    init(bookId: UUID, bookTitle: String, author: String, text: String, note: String? = nil, themeRaw: String = "editorial") {
        self.id = UUID()
        self.bookId = bookId
        self.bookTitle = bookTitle
        self.author = author
        self.text = text
        self.date = Date()
        self.note = note
        self.themeRaw = themeRaw
    }
}

@Model
final class SDReadingEvent {
    @Attribute(.unique) var id: UUID
    var bookId: UUID
    var bookTitle: String
    var author: String
    var typeRaw: String // "added", "progress50", "finished"
    var date: Date
    
    init(bookId: UUID, bookTitle: String, author: String, type: String) {
        self.id = UUID()
        self.bookId = bookId
        self.bookTitle = bookTitle
        self.author = author
        self.typeRaw = type
        self.date = Date()
    }
}
