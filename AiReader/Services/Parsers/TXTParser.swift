import Foundation
import os
import Combine

class TXTParser {
    func parseFile(at url: URL) -> (Book, BookContent)? {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            Log.error("Failed to read TXT file data at \(url.path): \(error.localizedDescription)", category: Log.parsing)
            return nil
        }
        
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
        
        var bookWithCount = book
        bookWithCount.totalParagraphs = paragraphs.count
        bookWithCount.totalCharacters = paragraphs.reduce(0) { $0 + $1.content.count }
        
        let content = BookContent(paragraphs: paragraphs)
        
        return (bookWithCount, content)
    }
}
