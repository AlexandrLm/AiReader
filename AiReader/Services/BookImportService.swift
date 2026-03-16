import Foundation
import SwiftUI
import os

/// Handles importing books from various formats (FB2, EPUB, TXT).
@MainActor
class BookImportService {
    
    private let databaseService: DatabaseService
    
    init(databaseService: DatabaseService) {
        self.databaseService = databaseService
    }
    
    /// Import a book from a source URL. Returns the imported Book and content on success.
    /// Handles both security-scoped URLs (from fileImporter picker) and regular sandbox
    /// URLs (files delivered via Share Sheet into Documents/Inbox).
    func importBook(
        from sourceURL: URL,
        existingBooks: [Book]
    ) async throws -> (Book, BookContent) {
        // Security-scoped resources are used for user-picked files outside sandbox.
        // Files arriving via Share Sheet land in Documents/Inbox and are regular URLs
        // (startAccessingSecurityScopedResource returns false for them — that's expected).
        let isSecurityScoped = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if isSecurityScoped { sourceURL.stopAccessingSecurityScopedResource() }
        }
        // Only fail if the file truly cannot be read (not just a non-scoped URL)
        guard isSecurityScoped || FileManager.default.isReadableFile(atPath: sourceURL.path) else {
            throw AppError.fileAccessDenied
        }
        
        guard ParserFactory.isSupported(sourceURL) else {
            throw AppError.unsupportedFormat
        }
        
        let fileName = sourceURL.lastPathComponent
        if fileName.contains("..") || fileName.contains("/") || fileName.contains("\\") {
            throw AppError.invalidFileName
        }
        
        let destinationURL = StorageService.bookURL(for: fileName)
        
        do {
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
        } catch {
            throw AppError.importFailed(error)
        }
        
        // FB2 Optimized Streaming Import
        if fileName.lowercased().hasSuffix("fb2") {
            do {
                return try await importFB2Streaming(at: destinationURL, fileName: fileName, existingBooks: existingBooks)
            } catch {
                do {
                    try FileManager.default.removeItem(at: destinationURL)
                } catch {
                    Log.general.error("Failed to remove temporary file after FB2 import error: \(error.localizedDescription)")
                }
                throw error
            }
        }
        
        // Standard Import for other formats
        do {
            let (newBook, content) = try await parseImportedBook(at: destinationURL, fileName: fileName, existingBooks: existingBooks)
            return (newBook, content)
        } catch {
            do {
                try FileManager.default.removeItem(at: destinationURL)
            } catch {
                Log.general.error("Failed to remove temporary file after parse error: \(error.localizedDescription)")
            }
            throw error
        }
    }
    
    // MARK: - Streaming Import
    
    private func importFB2Streaming(
        at url: URL,
        fileName: String,
        existingBooks: [Book]
    ) async throws -> (Book, BookContent) {
        if existingBooks.contains(where: { $0.fileName == fileName }) {
            throw AppError.bookAlreadyExists
        }
        
        let parser = FB2Parser()
        
        guard let (tempBook, _) = parser.parseFile(at: url, loadImages: false, metadataOnly: true) else {
            throw AppError.parseFailed
        }
        
        var bookToSave = tempBook
        bookToSave.fileName = fileName
        
        // Extract Cover
        if let coverData = parser.parseCover(at: url) {
            saveCover(data: coverData, fileName: fileName)
        }
        
        // Stream Content
        var allParagraphs: [Paragraph] = []
        var chapters: [Chapter] = []
        
        try await Task.detached(priority: .userInitiated) {
            nonisolated(unsafe) let streamParser = FB2Parser()
            
            let result = streamParser.parseFileAndSave(at: url) { batch in
                allParagraphs.append(contentsOf: batch)
            }
            
            guard let (_, parsedChapters) = result else {
                throw AppError.parseFailed
            }
            chapters = parsedChapters
        }.value
        
        bookToSave.totalParagraphs = allParagraphs.count
        bookToSave.totalCharacters = allParagraphs.reduce(0) { $0 + $1.content.count }
        let content = BookContent(paragraphs: allParagraphs, chapters: chapters)
        
        return (bookToSave, content)
    }
    
    // MARK: - Standard Import
    
    private func parseImportedBook(
        at url: URL,
        fileName: String,
        existingBooks: [Book]
    ) async throws -> (Book, BookContent) {
        return try await MainActor.run {
            guard let parser = ParserFactory.parser(for: url),
                  let (book, content) = parser.parse(at: url) else {
                throw AppError.parseFailed
            }
            
            if let coverData = parser.extractCover(at: url) {
                self.saveCover(data: coverData, fileName: fileName)
            }
            
            var newBook = book
            newBook.fileName = fileName
            newBook.totalParagraphs = content.paragraphs.count
            newBook.totalCharacters = content.paragraphs.reduce(0) { $0 + $1.content.count }
            
            if existingBooks.contains(where: { $0.fileName == newBook.fileName }) {
                throw AppError.bookAlreadyExists
            }
            
            return (newBook, content)
        }
    }
    
    // MARK: - Cover Saving
    
    func saveCover(data: Data, fileName: String) {
        let coverUrl = StorageService.coverURL(for: fileName)
        do {
            try data.write(to: coverUrl)
        } catch {
            Log.general.error("Failed to save cover for \(fileName): \(error.localizedDescription)")
        }
    }
}
