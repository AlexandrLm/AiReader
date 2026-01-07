//
//  DatabaseService.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import Foundation
import SwiftData

@MainActor
class DatabaseService {
    private let modelContainer: ModelContainer
    private let modelContext: ModelContext // Main context
    
    init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
        self.modelContext = modelContainer.mainContext
    }
    
    // MARK: - Fetching
    
    func fetchBooks() throws -> [SDBook] {
        let descriptor = FetchDescriptor<SDBook>(sortBy: [SortDescriptor(\.lastReadDate, order: .reverse)])
        return try modelContext.fetch(descriptor)
    }
    
    func updateProgress(bookId: UUID, position: Int, total: Int? = nil) async {
        let container = self.modelContainer
        
        await Task.detached(priority: .background) {
            let context = ModelContext(container)
            // Fetch book by ID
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
    
    // MARK: - Book Management
    
    func saveBook(_ book: Book, content: BookContent) async throws {
        // We perform saving on a background context to avoid blocking UI
        let container = self.modelContainer
        
        // Pass DTOs (Structs) to background
        // Map BookDTO -> SDBook
        
        try await Task.detached(priority: .userInitiated) {
            let context = ModelContext(container)
            // Disable autosave for batch performance
            context.autosaveEnabled = false
            
            // 1. Create SDBook
            let sdBook = SDBook(title: book.title, author: book.author, fileName: book.fileName)
            sdBook.totalParagraphs = content.paragraphs.count
            sdBook.isImported = true
            
            context.insert(sdBook)
            
            // 2. Create SDParagraphs in batches
            // Optimization: Create objects and insert
            // Map [ParagraphDTO] -> [SDParagraph]
            
            for (index, para) in content.paragraphs.enumerated() {
                // Determine type string
                let typeStr: String
                switch para.type {
                case .text: typeStr = "text"
                case .header: typeStr = "header"
                case .subtitle: typeStr = "subtitle"
                }
                
                let sdPara = SDParagraph(index: index, type: typeStr, content: para.content, id: para.id)
                sdPara.book = sdBook // Set relationship
                context.insert(sdPara)
                
                // Save periodically to avoid memory spike
                if index % 2000 == 0 {
                    try context.save()
                }
            }
            
            // 3. Create Chapters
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
            print("Database delete error: \(error)")
        }
    }
    
    func deleteAll() {
        try? modelContext.delete(model: SDBook.self)
        try? modelContext.delete(model: Translation.self) // Optional
        try? modelContext.save()
    }
}
