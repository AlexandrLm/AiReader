import Foundation
import os

final class FB2Parser: NSObject, XMLParserDelegate, @unchecked Sendable {
    private var currentElement: String = ""
    private var bookTitle: String = ""
    private var authorFirstName: String = ""
    private var authorLastName: String = ""
    private var paragraphs: [Paragraph] = []
    private var chapters: [Chapter] = []
    private var currentParagraph: String = ""
    private var currentType: ParagraphType = .text
    private var inBody: Bool = false
    private var inParagraph: Bool = false
    private var inSection: Bool = false
    private var inTitle: Bool = false
    private var binaryId: String? = nil
    private var currentBinaryString: String = "" 
    private var binaries: [String: Data] = [:]
    private var coverImageId: String? = nil
    private var parseImages: Bool = false 
    private var metadataOnly: Bool = false 
    private var inTitleInfo: Bool = false 
    private var wasAbortedForMetadata: Bool = false
    
    // Notes parsing
    private var notes: [String: String] = [:]
    private var parsingNotes: Bool = false
    private var currentNoteId: String?
    private var noteContentBuffer: String = ""
    
    // Inline formatting state
    private var inLink: Bool = false
    private var linkHref: String?
    
    // Callback for streaming (batch) updates
    private var onBatchUpdate: (([Paragraph]) -> Void)?
    private let batchSize = 2000
    
    override init() {
        super.init()
    }
    
    func parseFile(at url: URL, loadImages: Bool = false, metadataOnly: Bool = false) -> (Book, BookContent)? {
        self.parseImages = loadImages
        self.metadataOnly = metadataOnly
        self.onBatchUpdate = nil // No streaming
        
        // Use mappedIfSafe to avoid loading entire file into RAM (mmap)
        let data: Data
        do {
            data = try Data(contentsOf: url, options: .mappedIfSafe)
        } catch {
            Log.error("Failed to read file data at \(url.path): \(error.localizedDescription)", category: Log.parsing)
            return nil
        }
        
        let encodings: [String.Encoding] = [.utf8, .windowsCP1251, .isoLatin1]
        
        for encoding in encodings {
            if let result = tryParseWithEncoding(data: data, encoding: encoding) {
                return result
            }
        }
        
        return nil
    }
    
    func parseFileAndSave(at url: URL, onBatch: @escaping ([Paragraph]) -> Void) -> (Book, [Chapter])? {
        self.parseImages = false // Usually we don't need images during streaming text import, or handled separately
        self.metadataOnly = false
        self.onBatchUpdate = onBatch
        self.paragraphs = [] // Ensure clean start
        
        let data: Data
        do {
            data = try Data(contentsOf: url, options: .mappedIfSafe)
        } catch {
            Log.error("Failed to read file data for streaming at \(url.path): \(error.localizedDescription)", category: Log.parsing)
            return nil
        }
        
        let encodings: [String.Encoding] = [.utf8, .windowsCP1251, .isoLatin1]
        
        for encoding in encodings {
             if let result = tryParseWithEncodingStreaming(data: data, encoding: encoding) {
                 return result
             }
        }
        return nil
    }
    
    func parseCover(at url: URL) -> Data? {
        self.metadataOnly = false // Ensure we don't abort early
        let data: Data
        do {
            data = try Data(contentsOf: url, options: .mappedIfSafe)
        } catch {
            Log.error("Failed to read file data for cover at \(url.path): \(error.localizedDescription)", category: Log.parsing)
            return nil
        }
        
        let encodings: [String.Encoding] = [.utf8, .windowsCP1251, .isoLatin1]
        
        for encoding in encodings {
            if let result = tryParseCoverWithEncoding(data: data, encoding: encoding) {
                return result
            }
        }
        
        return nil
    }
    
    // Standard full parse
    private func tryParseWithEncoding(data: Data, encoding: String.Encoding) -> (Book, BookContent)? {
        let parser: XMLParser
        
        if encoding == .utf8 {
            parser = XMLParser(data: data)
        } else {
            guard let string = String(data: data, encoding: encoding),
                  let recodedData = string.data(using: .utf8) else {
                return nil
            }
            parser = XMLParser(data: recodedData)
        }
        
        parser.delegate = self
        parser.shouldResolveExternalEntities = true
        
        let success = parser.parse()
        if success || (metadataOnly && wasAbortedForMetadata) {
            let author = formatAuthor()
            let book = Book(
                title: bookTitle.isEmpty ? "Unknown Title" : bookTitle,
                author: author,
                fileName: ""
            )
            
            let paragraphsWithStableIds = paragraphs.enumerated().map { index, paragraph in
                paragraph.withStableId(index: index)
            }
            
            var content = BookContent(paragraphs: paragraphsWithStableIds)
            content.chapters = chapters
            content.binaries = binaries
            content.footnotes = notes
            
            resetState()
            return (book, content)
        }
        
        return nil
    }

    // Streaming parse
    private func tryParseWithEncodingStreaming(data: Data, encoding: String.Encoding) -> (Book, [Chapter])? {
        let parser: XMLParser
        
        if encoding == .utf8 {
            parser = XMLParser(data: data)
        } else {
             // For non-UTF8, we still have the memory penalty of conversion,
             // but at least we save on the Paragraph objects array.
            guard let string = String(data: data, encoding: encoding),
                  let recodedData = string.data(using: .utf8) else {
                return nil
            }
            parser = XMLParser(data: recodedData)
        }
        
        parser.delegate = self
        parser.shouldResolveExternalEntities = true
        
        if parser.parse() {
            // Send final batch
            if !paragraphs.isEmpty {
                 onBatchUpdate?(paragraphs)
                 paragraphs = []
            }
            
            let author = formatAuthor()
            let book = Book(
                title: bookTitle.isEmpty ? "Unknown Title" : bookTitle,
                author: author,
                fileName: ""
            )
            
            // Return only metadata - content is already sent
            let resultChapters = self.chapters
            resetState()
            return (book, resultChapters)
        }
        
        resetState()
        return nil
    }
    
    private func tryParseCoverWithEncoding(data: Data, encoding: String.Encoding) -> Data? {
        let parser: XMLParser
        
        if encoding == .utf8 {
            parser = XMLParser(data: data)
        } else {
            guard let string = String(data: data, encoding: encoding),
                  let recodedData = string.data(using: .utf8) else {
                return nil
            }
            parser = XMLParser(data: recodedData)
        }
        
        self.parseImages = true
        parser.delegate = self
        parser.shouldResolveExternalEntities = true
        parser.parse()
        
        var coverData: Data? = nil
        if let coverId = coverImageId {
            coverData = binaries[coverId]
        }
        
        resetState()
        return coverData
    }
    
    private var totalParsedParagraphs: Int = 0
    
    // ...

    private func resetState() {
        currentElement = ""
        bookTitle = ""
        authorFirstName = ""
        authorLastName = ""
        paragraphs = []
        chapters = []
        currentParagraph = ""
        currentType = .text
        inBody = false
        inParagraph = false
        inSection = false
        inTitle = false
        binaryId = nil
        currentBinaryString = ""
        binaries = [:]
        coverImageId = nil
        inTitleInfo = false
        onBatchUpdate = nil
        totalParsedParagraphs = 0
        wasAbortedForMetadata = false
        
        notes = [:]
        parsingNotes = false
        currentNoteId = nil
        noteContentBuffer = ""
        inLink = false
        linkHref = nil
    }
    
    // ...
    
    // MARK: - Helper Methods
    
    private func formatAuthor() -> String {
        var authorComponents: [String] = []
        if !authorFirstName.isEmpty { authorComponents.append(authorFirstName) }
        if !authorLastName.isEmpty { authorComponents.append(authorLastName) }
        return authorComponents.isEmpty ? "Unknown Author" : authorComponents.joined(separator: " ")
    }
    
    // MARK: - XMLParserDelegate
    
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        currentElement = elementName
        
        switch elementName {
        case "body":
            let name = attributeDict["name"] ?? ""
            if name == "notes" || name == "comments" {
                parsingNotes = true
            } else {
                inBody = true
                if inBody {
                    inSection = true
                }
            }
        case "section":
            if parsingNotes {
                if let id = attributeDict["id"] {
                    currentNoteId = id
                    noteContentBuffer = ""
                }
            } else if inBody {
                inSection = true
            }
        case "title-info":
            inTitleInfo = true
        case "title":
            if parsingNotes {
                // Notes titles handled as text for now
                inParagraph = true
                currentParagraph = ""
                currentType = .text
            } else if inBody || inSection {
                inTitle = true
                currentParagraph = ""
                currentType = .header
            }
        case "p":
            if !inTitle && (inBody || parsingNotes) {
                inParagraph = true
                currentParagraph = ""
                currentType = .text
            }
        case "subtitle":
            if inBody && !parsingNotes {
                inParagraph = true
                currentParagraph = ""
                currentType = .subtitle
            }
        case "binary":
            binaryId = attributeDict["id"]
            currentBinaryString = ""
        case "image":
            if let href = attributeDict["l:href"] ?? attributeDict["xlink:href"] {
                // If in title-info, it's cover
                if inTitleInfo {
                    coverImageId = href.hasPrefix("#") ? String(href.dropFirst()) : href
                } else if inParagraph {
                    // Inline image
                    let id = href.hasPrefix("#") ? String(href.dropFirst()) : href
                    currentParagraph.append("{{image:\(id)}}")
                }
            }
        case "a":
            if inParagraph, let type = attributeDict["type"], type == "note" {
                if let href = attributeDict["l:href"] ?? attributeDict["xlink:href"] {
                    inLink = true
                    linkHref = href.hasPrefix("#") ? String(href.dropFirst()) : href
                    currentParagraph.append("{{note:\(linkHref ?? "")|")
                }
            }
        default:
            break
        }
    }
    
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if currentElement == "binary", binaryId != nil {
            if parseImages {
                currentBinaryString.append(string)
            }
        }
        else if currentElement == "book-title" {
            bookTitle.append(string.trimmingCharacters(in: .whitespacesAndNewlines))
        } else if currentElement == "first-name" && inTitleInfo {
            authorFirstName.append(string.trimmingCharacters(in: .whitespacesAndNewlines))
        } else if currentElement == "last-name" && inTitleInfo {
            authorLastName.append(string.trimmingCharacters(in: .whitespacesAndNewlines))
        } else if inParagraph || inTitle {
             // Append to current paragraph buffer
            currentParagraph.append(string)
        }
    }
    
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        switch elementName {
        case "description":
            if metadataOnly {
                wasAbortedForMetadata = true
                parser.abortParsing()
            }
        case "body":
            if parsingNotes {
                parsingNotes = false
            } else {
                inBody = false
            }
        case "title-info":
            inTitleInfo = false
        case "section":
            if parsingNotes {
                if let id = currentNoteId {
                    notes[id] = noteContentBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
                    currentNoteId = nil
                }
            } else {
                inSection = false
            }
        case "a":
            if inLink {
                currentParagraph.append("}}")
                inLink = false
                linkHref = nil
            }
        case "title":
            if parsingNotes {
                // Treat note title as paragraph
                let cleaned = currentParagraph.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleaned.isEmpty {
                   noteContentBuffer.append(cleaned + "\n")
                }
                currentParagraph = ""
                inParagraph = false
            } else if inTitle {
                // ... logic for existing title ...
                let cleanedTitle = currentParagraph.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleanedTitle.isEmpty {
                    let chapterStartIndex = totalParsedParagraphs + paragraphs.count
                    paragraphs.append(Paragraph(type: .header, content: cleanedTitle))
                    chapters.append(Chapter(title: cleanedTitle, startIndex: chapterStartIndex))
                }
                currentParagraph = ""
                inTitle = false
                currentType = .text
            }
        case "p":
            if inParagraph {
                let cleanedParagraph = currentParagraph.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleanedParagraph.isEmpty {
                    if parsingNotes {
                        noteContentBuffer.append(cleanedParagraph + "\n")
                    } else {
                        let p = Paragraph(type: currentType, content: cleanedParagraph)
                        paragraphs.append(p)
                        // STREAMING LOGIC...
                        if let callback = onBatchUpdate {
                             if paragraphs.count >= batchSize {
                                 totalParsedParagraphs += paragraphs.count
                                 callback(paragraphs)
                                 paragraphs.removeAll(keepingCapacity: true)
                             }
                        }
                    }
                }
                currentParagraph = ""
                inParagraph = false
                currentType = .text
            }

        case "subtitle":
            if inParagraph {
                 let cleanedSubtitle = currentParagraph.trimmingCharacters(in: .whitespacesAndNewlines)
                 if !cleanedSubtitle.isEmpty {
                     paragraphs.append(Paragraph(type: .subtitle, content: cleanedSubtitle))
                 }
                 currentParagraph = ""
                 inParagraph = false
                 currentType = .text
            }
        case "binary":
            if parseImages, let id = binaryId, !currentBinaryString.isEmpty {
                if let data = Data(base64Encoded: currentBinaryString, options: .ignoreUnknownCharacters) {
                    binaries[id] = data
                }
                currentBinaryString = ""
                binaryId = nil
            }
        case "book-title", "first-name", "last-name":
            currentElement = ""
        default:
            break
        }
    }
    
    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        if wasAbortedForMetadata {
            return
        }
        if (parseError as NSError).code == 4 && metadataOnly {
            return
        }
        Log.error("XML Parser Error: \(parseError.localizedDescription) code: \((parseError as NSError).code)", category: Log.parsing)
    }
    
    func parserDidStartDocument(_ parser: XMLParser) {
        resetState()
    }
}

extension String.Encoding {
    nonisolated static let windowsCP1251 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.windowsCyrillic.rawValue)))
}