//
//  FB2Parser.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/02.
//

import Foundation

// MARK: - FB2 Parser
// Now that data models are in DomainModels.swift (Foundation only), 
// this class should not be inferred as MainActor.
// We explicitly mark it as NOT MainActor by not adding any attribute.
// Since it inherits NSObject, we verify usage.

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
    
    // Standard init
    override init() {
        super.init()
    }
    
    // MARK: - Public Methods
    
    func parseFile(at url: URL, loadImages: Bool = false, metadataOnly: Bool = false) -> (Book, BookContent)? {
        self.parseImages = loadImages
        self.metadataOnly = metadataOnly
        // Use mappedIfSafe to avoid loading entire file into RAM if possible (mmap)
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else {
            print("Failed to read file data")
            return nil
        }
        
        // Попытка определить кодировку и распарсить
        if let result = tryParseWithEncoding(data: data, encoding: .utf8) {
            return result
        }
        
        // Пробуем Windows-1251, если UTF-8 не сработал
        if let result = tryParseWithEncoding(data: data, encoding: .windowsCP1251) {
            return result
        }
        
        // Пробуем ISO-8859-1 как запасной вариант
        if let result = tryParseWithEncoding(data: data, encoding: .isoLatin1) {
            return result
        }
        
        print("Failed to parse FB2 file with any encoding")
        return nil
    }
    
    // Новый метод для получения только обложки
    func parseCover(at url: URL) -> Data? {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else {
            return nil
        }
        
        // Парсим только для получения обложки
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
    
    // MARK: - Private Methods
    
    private func tryParseWithEncoding(data: Data, encoding: String.Encoding) -> (Book, BookContent)? {
        guard let string = String(data: data, encoding: encoding) else {
            return nil
        }
        
        // Для XML парсинга нам нужен Data, но мы можем попробовать перекодировать
        if let recodedData = string.data(using: .utf8) {
            let parser = XMLParser(data: recodedData)
            parser.delegate = self
            parser.shouldResolveExternalEntities = true
            
            if parser.parse() {
                // Создаем объекты
                let author = formatAuthor()
                
                let book = Book(
                    title: bookTitle.isEmpty ? "Unknown Title" : bookTitle,
                    author: author,
                    fileName: "" // Будет установлено при сохранении
                )
                
                // Присваиваем стабильные ID параграфам на основе индекса и содержимого
                let paragraphsWithStableIds = paragraphs.enumerated().map { index, paragraph in
                    paragraph.withStableId(index: index)
                }
                
                var content = BookContent(paragraphs: paragraphsWithStableIds)
                content.chapters = chapters
                
                // Сброс состояния для следующего парсинга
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
            // Включаем парсинг изображений для обложки
            self.parseImages = true
            
            let parser = XMLParser(data: recodedData)
            parser.delegate = self
            parser.shouldResolveExternalEntities = true
            
            // Парсим только для получения обложки
            parser.parse()
            
            // Возвращаем обложку, если нашли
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
    
    // MARK: - XMLParserDelegate
    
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
            if inTitle {
                 // Ignore <p> inside title, just treat as text container
            } else if inBody {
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
            currentBinaryString = "" // Сбрасываем накопленную строку
        case "image":
            if let href = attributeDict["l:href"] ?? attributeDict["xlink:href"] {
                let id = href.hasPrefix("#") ? String(href.dropFirst()) : href
                // Сохраняем ID изображения для возможной обложки
                coverImageId = id
            }
        default:
            break
        }
    }
    
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if currentElement == "binary", let _ = binaryId {
            // Накапливаем строку без декодирования, только если нужно парсить изображения
            // Используем append для уменьшения аллокаций памяти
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
        } else if inParagraph {
            currentParagraph.append(string)
        } else if inTitle {
            currentParagraph.append(string)
        }
    }
    
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        switch elementName {
        case "description":
            // Если нужны только метаданные, останавливаем парсинг после описания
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
                    // Capture chapter before appending paragraph (index is current count)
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
                // Декодируем Base64 только здесь, после накопления всей строки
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
        // Игнорируем ошибки при принудительной остановке парсинга (metadataOnly)
        if (parseError as NSError).code == 4 { // NSXMLParserErrorDomain, code 4 = "Unexpected end of document"
            if metadataOnly {
                return // Это ожидаемое поведение при metadataOnly
            }
        }
        print("XML Parser Error: \(parseError.localizedDescription)")
    }
    
    // Добавим обработку недопустимых XML структур
    func parserDidStartDocument(_ parser: XMLParser) {
        // Сброс состояния перед началом парсинга
        resetState()
    }
}

// MARK: - String Encoding Extension
extension String.Encoding {
    static let windowsCP1251 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.windowsCyrillic.rawValue)))
}