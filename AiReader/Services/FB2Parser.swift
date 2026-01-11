import Foundation

class FB2Parser: NSObject, XMLParserDelegate {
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
    
    override init() {
        super.init()
    }
    
    func parseFile(at url: URL, loadImages: Bool = false, metadataOnly: Bool = false) -> (Book, BookContent)? {
        self.parseImages = loadImages
        self.metadataOnly = metadataOnly
        
        // Use mappedIfSafe to avoid loading entire file into RAM (mmap)
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else {
            print("Failed to read file data")
            return nil
        }
        
        if let result = tryParseWithEncoding(data: data, encoding: .utf8) {
            return result
        }
        
        if let result = tryParseWithEncoding(data: data, encoding: .windowsCP1251) {
            return result
        }
        
        if let result = tryParseWithEncoding(data: data, encoding: .isoLatin1) {
            return result
        }
        
        return nil
    }
    
    func parseCover(at url: URL) -> Data? {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else {
            return nil
        }
        
        if let result = tryParseCoverWithEncoding(data: data, encoding: .utf8) {
            return result
        }
        
        if let result = tryParseCoverWithEncoding(data: data, encoding: .windowsCP1251) {
            return result
        }
        
        if let result = tryParseCoverWithEncoding(data: data, encoding: .isoLatin1) {
            return result
        }
        
        return nil
    }
    
    private func tryParseWithEncoding(data: Data, encoding: String.Encoding) -> (Book, BookContent)? {
        guard let string = String(data: data, encoding: encoding) else {
            return nil
        }
        
        if let recodedData = string.data(using: .utf8) {
            let parser = XMLParser(data: recodedData)
            parser.delegate = self
            parser.shouldResolveExternalEntities = true
            
            if parser.parse() {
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
                
                resetState()
                return (book, content)
            }
        }
        
        return nil
    }
    
    private func tryParseCoverWithEncoding(data: Data, encoding: String.Encoding) -> Data? {
        guard let string = String(data: data, encoding: encoding) else {
            return nil
        }
        
        if let recodedData = string.data(using: .utf8) {
            self.parseImages = true
            let parser = XMLParser(data: recodedData)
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
        
        return nil
    }
    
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
    }
    
    private func formatAuthor() -> String {
        var authorComponents: [String] = []
        if !authorFirstName.isEmpty { authorComponents.append(authorFirstName) }
        if !authorLastName.isEmpty { authorComponents.append(authorLastName) }
        return authorComponents.isEmpty ? "Unknown Author" : authorComponents.joined(separator: " ")
    }
    
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        currentElement = elementName
        
        switch elementName {
        case "body":
            inBody = true
            if inBody {
                inSection = true
            }
        case "title-info":
            inTitleInfo = true
        case "title":
            if inBody || inSection {
                inTitle = true
                currentParagraph = ""
                currentType = .header
            }
        case "p":
            if !inTitle && inBody {
                inParagraph = true
                currentParagraph = ""
                currentType = .text
            }
        case "subtitle":
            if inBody {
                inParagraph = true
                currentParagraph = ""
                currentType = .subtitle
            }
        case "binary":
            binaryId = attributeDict["id"]
            currentBinaryString = ""
        case "image":
            if let href = attributeDict["l:href"] ?? attributeDict["xlink:href"] {
                coverImageId = href.hasPrefix("#") ? String(href.dropFirst()) : href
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
            currentParagraph.append(string)
        }
    }
    
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        switch elementName {
        case "description":
            if metadataOnly {
                parser.abortParsing()
            }
        case "body":
            inBody = false
        case "title-info":
            inTitleInfo = false
        case "section":
            inSection = false
        case "title":
            if inTitle {
                let cleanedTitle = currentParagraph.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleanedTitle.isEmpty {
                    let chapterIndex = paragraphs.count
                    paragraphs.append(Paragraph(type: .header, content: cleanedTitle))
                    chapters.append(Chapter(title: cleanedTitle, startIndex: chapterIndex))
                }
                currentParagraph = ""
                inTitle = false
                currentType = .text
            }
        case "p":
            if inParagraph {
                let cleanedParagraph = currentParagraph.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleanedParagraph.isEmpty {
                    paragraphs.append(Paragraph(type: currentType, content: cleanedParagraph))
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
        if (parseError as NSError).code == 4 && metadataOnly {
            return
        }
        print("XML Parser Error: \(parseError.localizedDescription)")
    }
    
    func parserDidStartDocument(_ parser: XMLParser) {
        resetState()
    }
}

extension String.Encoding {
    static let windowsCP1251 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.windowsCyrillic.rawValue)))
}