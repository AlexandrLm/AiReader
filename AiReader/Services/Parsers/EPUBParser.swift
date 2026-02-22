import Foundation
import os
import UIKit
import Combine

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
    
    
    func parseFile(at url: URL) -> (Book, BookContent)? {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        
        defer {
            do {
                try FileManager.default.removeItem(at: tempDir)
            } catch {
                Log.error("Failed to remove temporary directory after EPUB parse: \(error.localizedDescription)", category: Log.parsing)
            }
        }
        
        guard ZipUtils.unzip(sourceURL: url, destinationURL: tempDir) else {
            Log.error("Failed to unzip EPUB", category: Log.parsing)
            return nil
        }
        
        var opfPath = tempDir.appendingPathComponent("OEBPS/content.opf")
        if !FileManager.default.fileExists(atPath: opfPath.path) {
             opfPath = tempDir.appendingPathComponent("content.opf")
        }
        if !FileManager.default.fileExists(atPath: opfPath.path) {
            if let rootPath = parseContainer(at: tempDir) {
                opfPath = tempDir.appendingPathComponent(rootPath)
            }
        }
        
        guard FileManager.default.fileExists(atPath: opfPath.path) else {
            Log.error("Could not find content.opf", category: Log.parsing)
            return nil
        }
        
        guard parseOPF(at: opfPath) else { return nil }
        
        let opfDir = opfPath.deletingLastPathComponent()
        
        for id in spine {
            guard let href = manifest[id] else { continue }
            let fileURL = opfDir.appendingPathComponent(href)
            
            let startCount = paragraphs.count
            parseContentFile(at: fileURL)
            
            if paragraphs.count > startCount {
                var title = "Chapter"
                if let first = paragraphs[startCount...].first, first.type == .header {
                    title = first.content
                }
                
                chapters.append(Chapter(title: title, startIndex: startCount))
            }
        }
        
        let book = Book(
            title: metadataTitle.isEmpty ? "Unknown Title" : metadataTitle,
            author: metadataAuthor.isEmpty ? "Unknown Author" : metadataAuthor,
            fileName: url.lastPathComponent
        )
        var bookWithCount = book
        bookWithCount.totalParagraphs = paragraphs.count
        bookWithCount.totalCharacters = paragraphs.reduce(0) { $0 + $1.content.count }
        
        var content = BookContent(paragraphs: paragraphs)
        content.chapters = chapters
        
        return (bookWithCount, content)
    }

    func extractCover(at url: URL) -> Data? {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {
            do {
                try FileManager.default.removeItem(at: tempDir)
            } catch {
                Log.error("Failed to remove temporary directory after EPUB cover extraction: \(error.localizedDescription)", category: Log.parsing)
            }
        }
        
        guard ZipUtils.unzip(sourceURL: url, destinationURL: tempDir) else { return nil }
        
        var opfPath = tempDir.appendingPathComponent("OEBPS/content.opf")
        if !FileManager.default.fileExists(atPath: opfPath.path) {
             opfPath = tempDir.appendingPathComponent("content.opf")
        }
        if !FileManager.default.fileExists(atPath: opfPath.path) {
            if let rootPath = parseContainer(at: tempDir) {
                opfPath = tempDir.appendingPathComponent(rootPath)
            }
        }
        
        guard FileManager.default.fileExists(atPath: opfPath.path) else { return nil }
        
        // Parse OPF to find cover ID and manifest
        guard let parser = XMLParser(contentsOf: opfPath) else { return nil }
        let delegate = OPFDelegate()
        parser.delegate = delegate
        parser.parse()
        
        var coverHref: String? = nil
        
        // 1. Try to find cover ID from meta
        if let coverId = delegate.coverId {
            coverHref = delegate.manifest[coverId]
        }
        
        // 2. Try to find item with property="cover-image" if ID not found or href not found
        if coverHref == nil {
            coverHref = delegate.coverImageHref
        }
        
        // 3. Last resort: try to find file with "cover" or "thumb" in name in the manifest
        if coverHref == nil {
            coverHref = delegate.manifest.values.first { href in
                let lower = href.lowercased()
                return lower.contains("cover") || lower.contains("thumb")
            }
        }
        
        guard let href = coverHref else { return nil }
        
        let opfDir = opfPath.deletingLastPathComponent()
        let coverURL = opfDir.appendingPathComponent(href)
        
        do {
            return try Data(contentsOf: coverURL)
        } catch {
            Log.error("Failed to read EPUB cover data at \(coverURL.path): \(error.localizedDescription)", category: Log.parsing)
            return nil
        }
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
    var coverId: String? = nil
    var coverImageHref: String? = nil
    
    private var currentElement: String = ""
    
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        currentElement = elementName
        
        if elementName == "item" {
            if let id = attributeDict["id"], let href = attributeDict["href"] {
                manifest[id] = href
                
                // EPUB 3 support for cover image property
                if let properties = attributeDict["properties"], properties.contains("cover-image") {
                    coverImageHref = href
                }
            }
        } else if elementName == "itemref" {
            if let idref = attributeDict["idref"] {
                spine.append(idref)
            }
        } else if elementName == "meta" {
            // EPUB 2 support for cover image via name="cover"
            if attributeDict["name"] == "cover" {
                coverId = attributeDict["content"]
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
