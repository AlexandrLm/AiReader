import Foundation
import SwiftData

@Model
final class GlossaryItem {
    @Attribute(.unique) var id: UUID
    var bookId: UUID
    var term: String
    var translation: String
    var createdAt: Date
    
    init(bookId: UUID, term: String, translation: String) {
        self.id = UUID()
        self.bookId = bookId
        self.term = term
        self.translation = translation
        self.createdAt = Date()
    }
}
