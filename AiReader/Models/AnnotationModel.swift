import Foundation
import SwiftUI
import SwiftData

// MARK: - Annotation Color

enum AnnotationColor: String, CaseIterable, Codable, Sendable {
    case yellow
    case green
    case blue
    case pink
    case purple
    
    var displayName: String {
        switch self {
        case .yellow: return "Жёлтый"
        case .green: return "Зелёный"
        case .blue: return "Синий"
        case .pink: return "Розовый"
        case .purple: return "Фиолетовый"
        }
    }
    
    var color: Color {
        switch self {
        case .yellow: return Color(red: 1.0, green: 0.92, blue: 0.42)
        case .green: return Color(red: 0.56, green: 0.93, blue: 0.56)
        case .blue: return Color(red: 0.53, green: 0.81, blue: 0.98)
        case .pink: return Color(red: 1.0, green: 0.62, blue: 0.73)
        case .purple: return Color(red: 0.79, green: 0.65, blue: 0.96)
        }
    }
    
    nonisolated var uiColor: UIColor {
        switch self {
        case .yellow: return UIColor(red: 1.0, green: 0.92, blue: 0.42, alpha: 0.45)
        case .green: return UIColor(red: 0.56, green: 0.93, blue: 0.56, alpha: 0.45)
        case .blue: return UIColor(red: 0.53, green: 0.81, blue: 0.98, alpha: 0.45)
        case .pink: return UIColor(red: 1.0, green: 0.62, blue: 0.73, alpha: 0.45)
        case .purple: return UIColor(red: 0.79, green: 0.65, blue: 0.96, alpha: 0.45)
        }
    }
    
    /// Slightly more opaque for dark themes
    nonisolated var uiColorDark: UIColor {
        switch self {
        case .yellow: return UIColor(red: 0.65, green: 0.58, blue: 0.15, alpha: 0.50)
        case .green: return UIColor(red: 0.20, green: 0.55, blue: 0.20, alpha: 0.50)
        case .blue: return UIColor(red: 0.20, green: 0.45, blue: 0.65, alpha: 0.50)
        case .pink: return UIColor(red: 0.65, green: 0.25, blue: 0.35, alpha: 0.50)
        case .purple: return UIColor(red: 0.45, green: 0.28, blue: 0.65, alpha: 0.50)
        }
    }
}

// MARK: - Annotation Type

enum AnnotationType: String, Codable, Sendable {
    case highlight
    case note
}

// MARK: - SwiftData Model

@Model
final class SDAnnotation {
    @Attribute(.unique) var id: UUID
    var bookId: UUID
    var paragraphId: UUID
    var typeRaw: String         // "highlight" | "note"
    var text: String            // highlighted text
    var note: String?           // note text (only for type == .note)
    var colorRaw: String        // AnnotationColor rawValue
    var createdAt: Date
    var rangeLocation: Int      // offset within paragraph text
    var rangeLength: Int        // length of highlight
    
    init(
        bookId: UUID,
        paragraphId: UUID,
        type: AnnotationType,
        text: String,
        note: String? = nil,
        color: AnnotationColor = .yellow,
        rangeLocation: Int,
        rangeLength: Int
    ) {
        self.id = UUID()
        self.bookId = bookId
        self.paragraphId = paragraphId
        self.typeRaw = type.rawValue
        self.text = text
        self.note = note
        self.colorRaw = color.rawValue
        self.createdAt = Date()
        self.rangeLocation = rangeLocation
        self.rangeLength = rangeLength
    }
    
    var type: AnnotationType {
        AnnotationType(rawValue: typeRaw) ?? .highlight
    }
    
    var color: AnnotationColor {
        get { AnnotationColor(rawValue: colorRaw) ?? .yellow }
        set { colorRaw = newValue.rawValue }
    }
}

// MARK: - Lightweight Highlight Info for Rendering

struct AnnotationHighlight: Sendable {
    let annotationId: UUID
    let rangeLocation: Int
    let rangeLength: Int
    let color: AnnotationColor
    let hasNote: Bool
}

// MARK: - NSAttributedString Key

extension NSAttributedString.Key {
    nonisolated static let annotationId = NSAttributedString.Key("AiReader.AnnotationId")
}
