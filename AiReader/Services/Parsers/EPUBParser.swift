import Foundation
import UIKit

enum EPUBParserError: Error, LocalizedError {
    case unzipFailed
    case opfNotFound
    case parsingFailed
    case missingContent
    
    var errorDescription: String? {
        switch self {
        case .unzipFailed: return "Failed to unzip EPUB file"
        case .opfNotFound: return "Could not find content.opf"
        case .parsingFailed: return "Failed to parse XML content"
        case .missingContent: return "Book content is empty or invalid"
        }
    }
}

class EPUBParser: NSObject, XMLParserDelegate {
    private var currentElement: String = ""
    private var currentText: String = ""
    
    private var metadataTitle: String = ""
    private var metadataAuthor: String = ""
    private var manifest: [String: String] = [:]
    private var spine: [String] = []
    
    private var paragraphs: [Paragraph] = []
    private var chapters: [Chapter] = []
    
    private var inTitle: Bool = false
    private var inAuthor: Bool = false
    private var inParagraph: Bool = false
    private var inHeader: Bool = false
    
    private var tempDir: URL?
    
    func parseFile(at url: URL) async throws -> (Book, BookContent) {
        return try await Task.detached(priority: .userInitiated) {
            let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            // Can't assign to self.tempDir in a detached task easily if we want to be thread safe, 
            // but we are creating a new instance for each parse usually? 
            // Actually BookManager creates `let parser = EPUBParser()`.
            // However, `self` is captured. `EPUBParser` is a class.
            // Since `parseFile` is the only public entry point and we make a new parser instance per file in BookManager,
            // capture is fine, but we need to be careful about mutable state on `self` if we were reusing it.
            // Since we use a new instance per parse in BookManager, explicit thread safety isn't strictly required 
            // BUT proper design suggests avoiding shared mutable state across threads if possible.
            // For now, we will just use the logic as is but running on background.
            
            // We can't mutate `self.tempDir` safely if we access it from elsewhere. 
            // But `tempDir` is only used for cleanup in `defer` here locally mostly.
            // Actually line 25 `self.tempDir = tempDir` suggests it might be used elsewhere? 
            // No, it's private and only used in this function scope in the original code?
            // Actually line 21 defines it.
            // Let's rely on local variable for the task to be safe.
            
            defer {
                try? FileManager.default.removeItem(at: tempDir)
            }
            
            guard ZipUtils.unzip(sourceURL: url, destinationURL: tempDir) else {
                throw EPUBParserError.unzipFailed
            }
            
            var opfPath = tempDir.appendingPathComponent("OEBPS/content.opf")
            if !FileManager.default.fileExists(atPath: opfPath.path) {
                 opfPath = tempDir.appendingPathComponent("content.opf")
            }
            if !FileManager.default.fileExists(atPath: opfPath.path) {
                // We need to access `self` to call `parseContainer`, which uses `XMLParser`.
                // XMLParser delegate is `self`? No, `ContainerDelegate` is a nested class instance.
                // Wait, `parseContainer` uses a local `ContainerDelegate` instance. Safe.
                if let rootPath = self.parseContainer(at: tempDir) {
                    opfPath = tempDir.appendingPathComponent(rootPath)
                }
            }
            
            guard FileManager.default.fileExists(atPath: opfPath.path) else {
                throw EPUBParserError.opfNotFound
            }
            
            // parseOPF mutates `self` state (metadata, manifest, spine).
            // This is "okay" because we are in a detached task and no other thread should be touching this instance.
            guard self.parseOPF(at: opfPath) else { 
                throw EPUBParserError.parsingFailed 
            }
            
            let opfDir = opfPath.deletingLastPathComponent()
            
            for id in self.spine {
                guard let href = self.manifest[id] else { continue }
                let fileURL = opfDir.appendingPathComponent(href)
                
                let startCount = self.paragraphs.count
                // parseContentFile mutates `self.paragraphs`
                self.parseContentFile(at: fileURL)
                
                if self.paragraphs.count > startCount {
                    var title = "Chapter"
                    if let first = self.paragraphs[startCount...].first, first.type == .header {
                        title = first.content
                    }
                    
                    self.chapters.append(Chapter(title: title, startIndex: startCount))
                }
            }
            
            let book = Book(
                title: self.metadataTitle.isEmpty ? "Unknown Title" : self.metadataTitle,
                author: self.metadataAuthor.isEmpty ? "Unknown Author" : self.metadataAuthor,
                fileName: url.lastPathComponent
            )
            var bookWithCount = book
            bookWithCount.totalParagraphs = self.paragraphs.count
            
            var content = BookContent(paragraphs: self.paragraphs)
            content.chapters = self.chapters
            
            return (bookWithCount, content)
        }.value
    }
    
    private func parseContainer(at dir: URL) -> String? {
        let containerURL = dir.appendingPathComponent("META-INF/container.xml")
        guard let parser = XMLParser(contentsOf: containerURL) else { return nil }
        
        class ContainerDelegate: NSObject, XMLParserDelegate {
            var rootPath: String?
            func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
                if elementName == "rootfile", let path = attributeDict["full-path"] {
                    rootPath = path
                }
            }
        }
        
        let delegate = ContainerDelegate()
        parser.delegate = delegate
        parser.parse()
        return delegate.rootPath
    }
    
    private func parseOPF(at url: URL) -> Bool {
        guard let parser = XMLParser(contentsOf: url) else { return false }
        
        metadataTitle = ""
        metadataAuthor = ""
        manifest = [:]
        spine = []
        
        let delegate = OPFDelegate()
        parser.delegate = delegate
        let success = parser.parse()
        
        if success {
            self.metadataTitle = delegate.title
            self.metadataAuthor = delegate.author
            self.manifest = delegate.manifest
            self.spine = delegate.spine
        }
        
        return success
    }
    
    private func parseContentFile(at url: URL) {
        guard let parser = XMLParser(contentsOf: url) else { return }
        let delegate = ContentDelegate()
        parser.delegate = delegate
        parser.parse()
        
        let baseIndex = paragraphs.count
        let fileParagraphs = delegate.paragraphs.enumerated().map { (index, p) in
            p.withStableId(index: baseIndex + index)
        }
        paragraphs.append(contentsOf: fileParagraphs)
    }
}

class OPFDelegate: NSObject, XMLParserDelegate {
    var title: String = ""
    var author: String = ""
    var manifest: [String: String] = [:]
    var spine: [String] = []
    
    private var currentElement: String = ""
    
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        currentElement = elementName
        
        if elementName == "item" {
            if let id = attributeDict["id"], let href = attributeDict["href"] {
                manifest[id] = href
            }
        } else if elementName == "itemref" {
            if let idref = attributeDict["idref"] {
                spine.append(idref)
            }
        }
    }
    
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            if currentElement == "dc:title" {
                title += string 
            } else if currentElement == "dc:creator" {
                author += string
            }
        }
    }
    
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "dc:title" {
             title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if elementName == "dc:creator" {
             author = author.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        currentElement = ""
    }
}

class ContentDelegate: NSObject, XMLParserDelegate {
    var paragraphs: [Paragraph] = []
    private var currentElement: String = ""
    private var currentParagraphText: String = ""
    private var inParagraph: Bool = false
    private var inHeader: Bool = false
    
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        currentElement = elementName
        let tag = elementName.lowercased()
        
        if tag == "br" {
            if inParagraph || inHeader {
                currentParagraphText += "\n"
            }
        }
        
        if !inParagraph && !inHeader {
            if tag == "p" || tag == "div" {
                inParagraph = true
                currentParagraphText = ""
            } else if tag == "h1" || tag == "h2" || tag == "h3" || tag == "h4" || tag == "h5" || tag == "h6" {
                inHeader = true
                currentParagraphText = ""
            }
        }
    }
    
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inParagraph || inHeader {
            currentParagraphText += string
        }
    }
    
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let tag = elementName.lowercased()
        
        if inParagraph && (tag == "p" || tag == "div") {
            let clean = currentParagraphText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty {
                 paragraphs.append(Paragraph(type: .text, content: clean))
            }
            inParagraph = false
            currentParagraphText = ""
        } else if inHeader && (tag == "h1" || tag == "h2" || tag == "h3" || tag == "h4" || tag == "h5" || tag == "h6") {
            let clean = currentParagraphText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty {
                 paragraphs.append(Paragraph(type: .header, content: clean))
            }
            inHeader = false
            currentParagraphText = ""
        }
    }
}
