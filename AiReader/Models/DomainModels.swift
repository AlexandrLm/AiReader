import Foundation

struct Book: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var title: String
    var author: String
    var fileName: String
    var lastReadPosition: Int = 0
    var lastReadDate: Date?
    var totalParagraphs: Int = 0
    
    var url: URL {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documentsDirectory
            .appendingPathComponent("Books")
            .appendingPathComponent(fileName)
    }
    
    var coverUrl: URL {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let fileNameWithoutExtension = (fileName as NSString).deletingPathExtension
        return documentsDirectory
            .appendingPathComponent("Covers")
            .appendingPathComponent(fileNameWithoutExtension + ".jpg")
    }
    
    var progress: Double {
        guard totalParagraphs > 0 else { return 0 }
        return Double(lastReadPosition) / Double(totalParagraphs)
    }
    
    var isFinished: Bool {
        return progress > 0.95 // Read if > 95%
    }
    
    static func == (lhs: Book, rhs: Book) -> Bool {
        lhs.id == rhs.id
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

enum ParagraphType: String, Codable, Sendable {
    case text = "text"
    case header = "header"
    case subtitle = "subtitle"
}

struct Paragraph: Identifiable, Codable, Sendable {
    var id: UUID
    var type: ParagraphType
    var content: String
    
    init(type: ParagraphType, content: String) {
        self.id = UUID()
        self.type = type
        self.content = content
    }
    
    static func createId(index: Int, content: String) -> UUID {
        // Use stable hashing algorithm (DJB2)
        // Never use hashValue as it is randomized per app launch
        var hash: UInt64 = 5381
        
        for byte in content.utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        
        // Combine with index for uniqueness of identical phrases
        hash = ((hash << 5) &+ hash) &+ UInt64(index)
        
        // Convert UInt64 hash to UUID bytes
        let byte1 = UInt8((hash >> 56) & 0xFF)
        let byte2 = UInt8((hash >> 48) & 0xFF)
        let byte3 = UInt8((hash >> 40) & 0xFF)
        let byte4 = UInt8((hash >> 32) & 0xFF)
        let byte5 = UInt8((hash >> 24) & 0xFF)
        let byte6 = UInt8((hash >> 16) & 0xFF)
        let byte7 = UInt8((hash >> 8) & 0xFF)
        let byte8 = UInt8(hash & 0xFF)
        
        let invHash = ~hash
        let byte9 = UInt8((invHash >> 56) & 0xFF)
        let byte10 = UInt8((invHash >> 48) & 0xFF)
        let byte11 = UInt8((invHash >> 40) & 0xFF)
        let byte12 = UInt8((invHash >> 32) & 0xFF)
        let byte13 = UInt8((invHash >> 24) & 0xFF)
        let byte14 = UInt8((invHash >> 16) & 0xFF)
        let byte15 = UInt8((invHash >> 8) & 0xFF)
        let byte16 = UInt8(invHash & 0xFF)
        
        return UUID(uuid: (
            byte1, byte2, byte3, byte4, byte5, byte6, byte7, byte8,
            byte9, byte10, byte11, byte12, byte13, byte14, byte15, byte16
        ))
    }
    
    func withStableId(index: Int) -> Paragraph {
        return Paragraph(
            id: Paragraph.createId(index: index, content: self.content),
            type: self.type,
            content: self.content
        )
    }
    
    private init(id: UUID, type: ParagraphType, content: String) {
        self.id = id
        self.type = type
        self.content = content
    }
}

struct Chapter: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var title: String
    var startIndex: Int
}

struct BookContent: Identifiable, Codable, Sendable {
    var id = UUID()
    var paragraphs: [Paragraph]
    var chapters: [Chapter] = []
    
    var fullText: String {
        return paragraphs.map { $0.content }.joined(separator: "\n\n")
    }
    
    var textOnly: [String] {
        return paragraphs.filter { $0.type == .text || $0.type == .subtitle }.map { $0.content }
    }
}
