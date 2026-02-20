import Foundation
import Combine

// MARK: - BookParser Protocol

/// A protocol that defines the interface for book file parsers.
/// Implementations parse different book formats (FB2, EPUB, TXT) into a common Book and BookContent model.
protocol BookParser {
    /// The file extensions this parser supports.
    static var supportedExtensions: [String] { get }
    
    /// Parses a book file at the given URL.
    /// - Parameter url: The URL of the book file.
    /// - Returns: A tuple of (Book, BookContent) if parsing succeeds, nil otherwise.
    func parse(at url: URL) -> (Book, BookContent)?
    
    /// Extracts cover image data from the book file.
    /// - Parameter url: The URL of the book file.
    /// - Returns: Cover image data if available, nil otherwise.
    func extractCover(at url: URL) -> Data?
}

// MARK: - Default Implementation

extension BookParser {
    /// Default implementation returns nil (no cover support).
    func extractCover(at url: URL) -> Data? {
        return nil
    }
}

// MARK: - Parser Factory

/// Factory for creating appropriate parser based on file extension.
enum ParserFactory {
    /// Creates a parser for the given file URL.
    /// - Parameter url: The URL of the book file.
    /// - Returns: An appropriate BookParser implementation, or nil if format is unsupported.
    static func parser(for url: URL) -> BookParser? {
        let ext = url.pathExtension.lowercased()
        
        switch ext {
        case "fb2":
            return FB2ParserAdapter()
        case "epub":
            return EPUBParserAdapter()
        case "txt":
            return TXTParserAdapter()
        default:
            return nil
        }
    }
    
    /// Checks if the file extension is supported.
    static func isSupported(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return AppConfiguration.FileTypes.supportedExtensions.contains(ext)
    }
}

// MARK: - Parser Adapters

/// Adapter for FB2Parser to conform to BookParser protocol.
struct FB2ParserAdapter: BookParser {
    static var supportedExtensions: [String] { ["fb2"] }
    
    func parse(at url: URL) -> (Book, BookContent)? {
        let parser = FB2Parser()
        return parser.parseFile(at: url)
    }
    
    func extractCover(at url: URL) -> Data? {
        let parser = FB2Parser()
        return parser.parseCover(at: url)
    }
}

/// Adapter for EPUBParser to conform to BookParser protocol.
struct EPUBParserAdapter: BookParser {
    static var supportedExtensions: [String] { ["epub"] }
    
    func parse(at url: URL) -> (Book, BookContent)? {
        let parser = EPUBParser()
        return parser.parseFile(at: url)
    }
    
    func extractCover(at url: URL) -> Data? {
        let parser = EPUBParser()
        return parser.extractCover(at: url)
    }
}

/// Adapter for TXTParser to conform to BookParser protocol.
struct TXTParserAdapter: BookParser {
    static var supportedExtensions: [String] { ["txt"] }
    
    func parse(at url: URL) -> (Book, BookContent)? {
        let parser = TXTParser()
        return parser.parseFile(at: url)
    }
}
