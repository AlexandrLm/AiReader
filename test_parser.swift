//
//  test_parser.swift
//  AiReader
//
//  Тестовый скрипт для проверки FB2 парсера
//  Запустить в терминале: swift test_parser.swift
//

import Foundation

// Импортируем классы из проекта
// Для теста мы просто скопируем необходимые части

struct Book: Identifiable, Codable {
    var id = UUID()
    var title: String
    var author: String
    var coverImage: Data?
    var filePath: URL
    var lastReadPosition: Int = 0
    var lastReadDate: Date?
}

struct BookContent: Identifiable {
    var id = UUID()
    var paragraphs: [String]
    var fullText: String {
        return paragraphs.joined(separator: "\n\n")
    }
}

class FB2Parser: NSObject, XMLParserDelegate {
    private var currentElement: String = ""
    private var bookTitle: String = ""
    private var authorFirstName: String = ""
    private var authorLastName: String = ""
    private var paragraphs: [String] = []
    private var currentParagraph: String = ""
    private var inBody: Bool = false
    private var inParagraph: Bool = false
    
    func parseFile(at url: URL) -> (Book, BookContent)? {
        guard let data = try? Data(contentsOf: url) else {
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
        
        print("Failed to parse FB2 file with any encoding")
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
                    coverImage: nil,
                    filePath: URL(fileURLWithPath: "")
                )
                
                let content = BookContent(paragraphs: paragraphs.filter { !$0.isEmpty })
                resetState()
                
                return (book, content)
            }
        }
        
        return nil
    }
    
    private func resetState() {
        currentElement = ""
        bookTitle = ""
        authorFirstName = ""
        authorLastName = ""
        paragraphs = []
        currentParagraph = ""
        inBody = false
        inParagraph = false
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
        case "p":
            if inBody {
                inParagraph = true
                currentParagraph = ""
            }
        default:
            break
        }
    }
    
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if currentElement == "book-title" {
            bookTitle += string.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if currentElement == "first-name" {
            authorFirstName += string.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if currentElement == "last-name" {
            authorLastName += string.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if inParagraph {
            currentParagraph += string
        }
    }
    
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        switch elementName {
        case "body":
            inBody = false
        case "p":
            if inParagraph {
                let cleanedParagraph = currentParagraph.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleanedParagraph.isEmpty {
                    paragraphs.append(cleanedParagraph)
                }
                currentParagraph = ""
                inParagraph = false
            }
        case "book-title", "first-name", "last-name":
            currentElement = ""
        default:
            break
        }
    }
    
    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        print("XML Parser Error: \(parseError.localizedDescription)")
    }
}

extension String.Encoding {
    static let windowsCP1251 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.windowsCyrillic.rawValue)))
}

// MARK: - Test Execution
let parser = FB2Parser()
let testFileURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("test_book.fb2")

print("Тестирование FB2 парсера...")
print("Файл: \(testFileURL.path)")

if let (book, content) = parser.parseFile(at: testFileURL) {
    print("\n✅ Успешно распарсено!")
    print("Название: \(book.title)")
    print("Автор: \(book.author)")
    print("Количество абзацев: \(content.paragraphs.count)")
    print("\nТекст:")
    for (index, paragraph) in content.paragraphs.enumerated() {
        print("\(index + 1). \(paragraph)")
    }
} else {
    print("\n❌ Ошибка парсинга")
}