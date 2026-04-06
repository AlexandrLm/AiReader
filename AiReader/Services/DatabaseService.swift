import Foundation
import SwiftData
import os

@MainActor
class DatabaseService {
    private let modelContainer: ModelContainer
    private let modelContext: ModelContext
    
    init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
        self.modelContext = modelContainer.mainContext
    }
    
    func fetchBooks() throws -> [SDBook] {
        let descriptor = FetchDescriptor<SDBook>(sortBy: [SortDescriptor(\.lastReadDate, order: .reverse)])
        return try modelContext.fetch(descriptor)
    }
    
    func fetchFolders() throws -> [SDFolder] {
        let descriptor = FetchDescriptor<SDFolder>(sortBy: [SortDescriptor(\.sortOrder, order: .forward), SortDescriptor(\.createdAt, order: .forward)])
        return try modelContext.fetch(descriptor)
    }
    
    func createFolder(name: String) throws -> UUID {
        let folder = SDFolder(name: name)
        modelContext.insert(folder)
        try modelContext.save()
        return folder.id
    }
    
    func deleteFolder(id: UUID) throws {
        try modelContext.delete(model: SDFolder.self, where: #Predicate { $0.id == id })
        try modelContext.save()
    }
    
    func renameFolder(id: UUID, newName: String) async throws {
        let container = self.modelContainer
        
        try await Task.detached(priority: .userInitiated) {
            let context = ModelContext(container)
            let descriptor = FetchDescriptor<SDFolder>(predicate: #Predicate { $0.id == id })
            
            if let folder = try context.fetch(descriptor).first {
                folder.name = newName
                try context.save()
            }
        }.value
    }
    
    func updateFolderOrder(orders: [UUID: Int]) async throws {
        let container = self.modelContainer
        
        try await Task.detached(priority: .userInitiated) {
            let context = ModelContext(container)
            
            // Batch update is most efficient
            for (id, order) in orders {
                let descriptor = FetchDescriptor<SDFolder>(predicate: #Predicate { $0.id == id })
                if let folder = try context.fetch(descriptor).first {
                    folder.sortOrder = order
                }
            }
            try context.save()
        }.value
    }
    
    func moveBookToFolder(bookId: UUID, folderId: UUID?) async throws {
        let container = self.modelContainer
        
        try await Task.detached(priority: .userInitiated) {
            let context = ModelContext(container)
            
            let bookDescriptor = FetchDescriptor<SDBook>(predicate: #Predicate { $0.id == bookId })
            guard let book = try context.fetch(bookDescriptor).first else { return }
            
            if let fId = folderId {
                let folderDescriptor = FetchDescriptor<SDFolder>(predicate: #Predicate { $0.id == fId })
                book.folder = try context.fetch(folderDescriptor).first
            } else {
                book.folder = nil
            }
            
            try context.save()
        }.value
    }
    
    func updateBookMetadata(bookId: UUID, title: String, author: String) async throws {
        let container = self.modelContainer
        
        try await Task.detached(priority: .userInitiated) {
            let context = ModelContext(container)
            
            let descriptor = FetchDescriptor<SDBook>(predicate: #Predicate { $0.id == bookId })
            if let book = try context.fetch(descriptor).first {
                book.title = title
                book.author = author
                try context.save()
            }
        }.value
    }
    
    func updateProgress(bookId: UUID, position: Int, total: Int? = nil, paragraphId: UUID? = nil) async {
        let container = self.modelContainer
        let paragraphIdString = paragraphId?.uuidString
        
        await Task.detached(priority: .background) {
            let context = ModelContext(container)
            let descriptor = FetchDescriptor<SDBook>(predicate: #Predicate { $0.id == bookId })
            
            do {
                if let book = try context.fetch(descriptor).first {
                    book.lastReadPosition = position
                    book.lastReadDate = Date()
                    if let paragraphIdStr = paragraphIdString {
                        book.lastReadParagraphId = paragraphIdStr
                    }
                    if let total = total {
                         book.totalParagraphs = total
                    }
                    try context.save()
                }
            } catch {
                Log.database.error("Failed to update progress: \(error.localizedDescription)")
            }
        }.value
    }
    
    /// Synchronous version for critical saves (like app termination)
    func updateProgressSync(bookId: UUID, position: Int, total: Int? = nil, paragraphId: UUID? = nil) {
        let descriptor = FetchDescriptor<SDBook>(predicate: #Predicate { $0.id == bookId })
        
        do {
            if let book = try modelContext.fetch(descriptor).first {
                book.lastReadPosition = position
                book.lastReadDate = Date()
                if let paragraphIdStr = paragraphId?.uuidString {
                    book.lastReadParagraphId = paragraphIdStr
                }
                if let total = total {
                     book.totalParagraphs = total
                }
                try modelContext.save()
                Log.database.info("Synchronous progress save for \(bookId)")
            }
        } catch {
            Log.database.error("Synchronous progress save failed for \(bookId): \(error.localizedDescription)")
        }
    }
    
    func saveBook(_ book: Book, content: BookContent) async throws {
        // Perform saving on a background context to avoid blocking UI
        let container = self.modelContainer
        
        try await Task.detached(priority: .userInitiated) {
            let context = ModelContext(container)
            context.autosaveEnabled = false
            
            let sdBook = SDBook(title: book.title, author: book.author, fileName: book.fileName)
            sdBook.totalParagraphs = content.paragraphs.count
            sdBook.totalCharacters = content.paragraphs.reduce(0) { $0 + $1.content.count }
            sdBook.isImported = true
            
            context.insert(sdBook)
            
            // Paragraphs are stored in JSON cache only (no SDParagraph)
            
            for chapter in content.chapters {
                let sdChapter = SDChapter(title: chapter.title, startIndex: chapter.startIndex)
                sdChapter.book = sdBook
                context.insert(sdChapter)
            }
            
            try context.save()
        }.value
    }
    
    func deleteBook(id: UUID) {
        do {
            try modelContext.delete(model: SDBook.self, where: #Predicate { $0.id == id })
             try modelContext.save()
        } catch {
            Log.database.error("Delete error: \(error.localizedDescription)")
        }
    }
    
}
