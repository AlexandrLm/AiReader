//
//  TXTParser.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import Foundation

class TXTParser {
    
    func parseFile(at url: URL) -> (Book, BookContent)? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        
        // Try to decode with common encodings
        let string: String
        if let decoded = String(data: data, encoding: .utf8) {
            string = decoded
        } else if let decoded = String(data: data, encoding: .windowsCP1251) {
            string = decoded
        } else if let decoded = String(data: data, encoding: .isoLatin1) {
            string = decoded
        } else {
            return nil
        }
        
        let fileName = url.lastPathComponent
        let title = url.deletingPathExtension().lastPathComponent
        
        // Basic parsing: Split by double newlines for paragraphs
        // We will treat single newlines as wrapping within a paragraph unless they are clearly list items?
        // Let's stick to: Double newline = new paragraph. Single newline = join with space (or keep as is if we want exact).
        // For ebook readers, normally we reflow text. So we should join single lines into paragraphs.
        
        let rawParagraphs = string.components(separatedBy: "\n\n")
        var paragraphs: [Paragraph] = []
        
        for (index, raw) in rawParagraphs.enumerated() {
            let formated = raw.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            if !formated.isEmpty {
                paragraphs.append(Paragraph(type: .text, content: formated).withStableId(index: index))
            }
        }
        
        let book = Book(
            title: title,
            author: "Unknown Author",
            fileName: fileName
        )
        // Set total manually since init doesn't take it? Or property?
        var bookWithCount = book
        bookWithCount.totalParagraphs = paragraphs.count
        
        let content = BookContent(paragraphs: paragraphs)
        
        return (bookWithCount, content)
    }
}
