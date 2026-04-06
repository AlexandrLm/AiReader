import Foundation
import SwiftData

@Model
final class SDBook {
    @Attribute(.unique) var id: UUID
    var title: String
    var author: String
    var fileName: String
    
    var importDate: Date
    var lastReadDate: Date
    var lastReadPosition: Int
    var lastReadParagraphId: String?
    var totalParagraphs: Int
    var totalCharacters: Int
    var isImported: Bool
    
    @Relationship(deleteRule: .cascade) var chapters: [SDChapter] = []
    
    @Relationship(inverse: \SDFolder.books) var folder: SDFolder?
    
    init(title: String, author: String, fileName: String) {
        self.id = UUID()
        self.title = title
        self.author = author
        self.fileName = fileName
        self.importDate = Date()
        self.lastReadDate = Date()
        self.lastReadPosition = 0
        self.totalParagraphs = 0
        self.totalCharacters = 0
        self.isImported = false
    }
}

@Model
final class SDFolder {
    @Attribute(.unique) var id: UUID
    var name: String
    var createdAt: Date
    var sortOrder: Int = 0
    
    @Relationship(deleteRule: .nullify) var books: [SDBook] = []
    
    init(name: String, sortOrder: Int = 0) {
        self.id = UUID()
        self.name = name
        self.createdAt = Date()
        self.sortOrder = sortOrder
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



// MARK: - Domain Model Mapping

extension SDBook {
    /// Converts SwiftData model to domain model for use in ViewModels and Views
    var domainModel: Book {
        var book = Book(
            id: id,
            title: title,
            author: author,
            fileName: fileName
        )
        book.lastReadPosition = lastReadPosition
        book.lastReadParagraphId = lastReadParagraphId.flatMap { UUID(uuidString: $0) }
        book.lastReadDate = lastReadDate
        book.totalParagraphs = totalParagraphs
        book.totalCharacters = totalCharacters
        book.folderId = folder?.id
        book.folderName = folder?.name
        return book
    }
}
