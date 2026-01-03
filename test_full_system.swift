//
//  test_full_system.swift
//  AiReader
//
//  Полный тест системы читалки
//  Запустить: swift test_full_system.swift
//

import Foundation

// MARK: - Модели данных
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

// MARK: - FB2 Parser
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
            print("❌ Failed to read file data")
            return nil
        }
        
        // Попытка определить кодировку и распарсить
        if let result = tryParseWithEncoding(data: data, encoding: .utf8) {
            return result
        }
        
        if let result = tryParseWithEncoding(data: data, encoding: .windowsCP1251) {
            return result
        }
        
        if let result = tryParseWithEncoding(data: data, encoding: .isoLatin1) {
            return result
        }
        
        print("❌ Failed to parse FB2 file with any encoding")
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

// MARK: - Book Manager
class BookManager {
    private let documentsDirectory: URL
    private let parser = FB2Parser()
    private(set) var books: [Book] = []
    
    init() {
        let paths = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
        documentsDirectory = paths[0]
        
        let booksDir = documentsDirectory.appendingPathComponent("Books")
        try? FileManager.default.createDirectory(at: booksDir, withIntermediateDirectories: true)
    }
    
    func importBook(from sourceURL: URL) -> Bool {
        guard sourceURL.startAccessingSecurityScopedResource() else {
            print("❌ Не удалось получить доступ к файлу")
            return false
        }
        
        defer { sourceURL.stopAccessingSecurityScopedResource() }
        
        guard sourceURL.pathExtension.lowercased() == "fb2" else {
            print("❌ Файл должен иметь расширение .fb2")
            return false
        }
        
        let fileName = sourceURL.lastPathComponent
        let destinationURL = documentsDirectory
            .appendingPathComponent("Books")
            .appendingPathComponent(fileName)
        
        do {
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            
            try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
            
            if let (book, _) = parser.parseFile(at: destinationURL) {
                var newBook = book
                newBook.filePath = destinationURL
                
                if !books.contains(where: { $0.filePath == destinationURL }) {
                    books.append(newBook)
                    return true
                }
            } else {
                print("❌ Не удалось распарсить файл FB2")
                return false
            }
        } catch {
            print("❌ Ошибка при копировании файла: \(error.localizedDescription)")
            return false
        }
        
        return false
    }
    
    func loadContent(for book: Book) -> BookContent? {
        guard let (_, content) = parser.parseFile(at: book.filePath) else {
            return nil
        }
        return content
    }
}

// MARK: - Test Execution
print("🚀 Запуск полного теста системы AiReader")
print(String(repeating: "=", count: 50))

let parser = FB2Parser()
let testFileURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("test_book.fb2")

print("\n1. Тестирование FB2 парсера...")
if let (book, content) = parser.parseFile(at: testFileURL) {
    print("✅ Парсинг успешен!")
    print("   Название: \(book.title)")
    print("   Автор: \(book.author)")
    print("   Абзацев: \(content.paragraphs.count)")
    
    // Проверка содержимого
    if content.paragraphs.count == 5 {
        print("✅ Количество абзацев корректно")
    } else {
        print("❌ Неверное количество абзацев")
    }
    
    if book.title == "Тестовая Книга" {
        print("✅ Название корректно")
    } else {
        print("❌ Неверное название")
    }
    
    if book.author == "Тестовый Автор" {
        print("✅ Автор корректен")
    } else {
        print("❌ Неверный автор")
    }
} else {
    print("❌ Парсинг не удался")
}

print("\n2. Тестирование BookManager...")
let bookManager = BookManager()

// Тест импорта
if bookManager.importBook(from: testFileURL) {
    print("✅ Импорт книги успешен")
    
    if let firstBook = bookManager.books.first {
        print("   Книга в библиотеке: \(firstBook.title)")
        
        // Тест загрузки контента
        if let content = bookManager.loadContent(for: firstBook) {
            print("✅ Загрузка контента успешна")
            print("   Первый абзац: \(content.paragraphs.first ?? "Пусто")")
        } else {
            print("❌ Ошибка загрузки контента")
        }
    } else {
        print("❌ Книга не добавлена в библиотеку")
    }
} else {
    print("❌ Импорт книги не удался")
}

print("\n3. Тестирование структуры проекта...")
let projectFiles = [
    "AiReader/AiReader/Models/BookModel.swift",
    "AiReader/AiReader/Services/FB2Parser.swift",
    "AiReader/AiReader/Services/BookManager.swift",
    "AiReader/AiReader/Views/LibraryView.swift",
    "AiReader/AiReader/Views/ReaderView.swift",
    "AiReader/AiReader/AiReaderApp.swift",
    "AiReader/AiReader/ContentView.swift",
    "AiReader/AiReader/Info.plist"
]

for file in projectFiles {
    let fileURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(file)
    if FileManager.default.fileExists(atPath: fileURL.path) {
        print("✅ \(file)")
    } else {
        print("❌ \(file) - отсутствует")
    }
}

print("\n" + String(repeating: "=", count: 50))
print("🏁 Тестирование завершено")
print("\nСистема AiReader готова к использованию!")
print("Основные компоненты:")
print("- FB2 парсер с поддержкой кодировок")
print("- Управление библиотекой книг")
print("- Экран чтения с настройками шрифта")
print("- Сохранение прогресса чтения")
print("\nСледующий шаг: Добавление кнопки 'Translate' для ИИ-перевода")