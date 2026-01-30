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
    
    func updateProgress(bookId: UUID, position: Int, total: Int? = nil) async {
        let container = self.modelContainer
        
        await Task.detached(priority: .background) {
            let context = ModelContext(container)
            let descriptor = FetchDescriptor<SDBook>(predicate: #Predicate { $0.id == bookId })
            
            if let book = try? context.fetch(descriptor).first {
                book.lastReadPosition = position
                book.lastReadDate = Date()
                if let total = total {
                     book.totalParagraphs = total
                }
                try? context.save()
            }
        }.value
    }
    
    /// Synchronous version for critical saves (like app termination)
    func updateProgressSync(bookId: UUID, position: Int, total: Int? = nil) {
        let descriptor = FetchDescriptor<SDBook>(predicate: #Predicate { $0.id == bookId })
        
        if let book = try? modelContext.fetch(descriptor).first {
            book.lastReadPosition = position
            book.lastReadDate = Date()
            if let total = total {
                 book.totalParagraphs = total
            }
            try? modelContext.save()
            Log.database.info("Synchronous progress save for \(bookId)")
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
            sdBook.isImported = true
            
            context.insert(sdBook)
            
            for (index, para) in content.paragraphs.enumerated() {
                let typeStr: String
                switch para.type {
                case .text: typeStr = "text"
                case .header: typeStr = "header"
                case .subtitle: typeStr = "subtitle"
                }
                
                let sdPara = SDParagraph(index: index, type: typeStr, content: para.content, id: para.id)
                sdPara.book = sdBook
                context.insert(sdPara)
                
                // Save periodically to avoid memory spikes
                if index % 2000 == 0 {
                    try context.save()
                }
            }
            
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
    
    // MARK: - Streaming Import Support
    
    func createBookEntry(_ book: Book) async throws -> UUID {
        let container = self.modelContainer
        
        return try await Task.detached(priority: .userInitiated) {
            let context = ModelContext(container)
            // Check if book already exists to avoid duplicates (though logic in Manager should handle this too)
             // Ideally handled by caller, but we create a fresh entry here.
            
            let sdBook = SDBook(title: book.title, author: book.author, fileName: book.fileName)
            sdBook.isImported = true
            sdBook.lastReadDate = Date()
            
            context.insert(sdBook)
            try context.save()
            return sdBook.id
        }.value
    }
    
    func saveParagraphBatch(bookId: UUID, paragraphs: [Paragraph], startIndex: Int) async throws {
        let container = self.modelContainer
        
        try await Task.detached(priority: .userInitiated) {
            let context = ModelContext(container)
            context.autosaveEnabled = false
            
            let descriptor = FetchDescriptor<SDBook>(predicate: #Predicate { $0.id == bookId })
            guard let book = try context.fetch(descriptor).first else { return }
            
            for (offset, para) in paragraphs.enumerated() {
                let actualIndex = startIndex + offset
                
                let typeStr: String
                switch para.type {
                case .text: typeStr = "text"
                case .header: typeStr = "header"
                case .subtitle: typeStr = "subtitle"
                }
                
                let sdPara = SDParagraph(index: actualIndex, type: typeStr, content: para.content, id: para.id)
                sdPara.book = book
                context.insert(sdPara)
            }
            
            try context.save()
        }.value
    }
    
    func finalizeBookImport(bookId: UUID, totalParagraphs: Int, chapters: [Chapter]) async throws {
        let container = self.modelContainer
        
        try await Task.detached(priority: .userInitiated) {
            let context = ModelContext(container)
            let descriptor = FetchDescriptor<SDBook>(predicate: #Predicate { $0.id == bookId })
            guard let book = try context.fetch(descriptor).first else { return }
            
            book.totalParagraphs = totalParagraphs
            
            for chapter in chapters {
                let sdChapter = SDChapter(title: chapter.title, startIndex: chapter.startIndex)
                sdChapter.book = book
                context.insert(sdChapter)
            }
            
            try context.save()
        }.value
    }

}
