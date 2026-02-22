import Foundation
import SwiftUI

enum ReaderFont: String, CaseIterable, Identifiable, Sendable {
    case system = "SF Pro"
    case newYork = "New York"
    case georgia = "Georgia"
    case palatino = "Palatino"
    case charter = "Charter"
    case literata = "Literata"
    case iowan = "Iowan Old Style"
    case baskerville = "Baskerville"
    case seravek = "Seravek"
    
    var id: String { rawValue }
    
    var displayName: String { rawValue }
    
    var isCustomFont: Bool {
        switch self {
        case .system, .newYork: return false
        default: return true
        }
    }
    
    nonisolated var fontFamily: String? {
        switch self {
        case .system, .newYork: return nil
        case .georgia: return "Georgia"
        case .palatino: return "Palatino"
        case .charter: return "Charter"
        case .literata: return "Literata"
        case .iowan: return "Iowan Old Style"
        case .baskerville: return "Baskerville"
        case .seravek: return "Seravek"
        }
    }
    
    nonisolated var isAvailable: Bool {
        switch self {
        case .system, .newYork: return true
        default:
            guard let family = fontFamily else { return true }
            return UIFont(name: family, size: 12) != nil
        }
    }
    
    var design: Font.Design {
        switch self {
        case .system: return .default
        case .newYork, .georgia, .palatino, .charter, .literata, .iowan, .baskerville: return .serif
        case .seravek: return .default
        }
    }
    
    nonisolated var uiSystemDesign: UIFontDescriptor.SystemDesign {
        switch self {
        case .system: return .default
        case .newYork, .georgia, .palatino, .charter, .literata, .iowan, .baskerville: return .serif
        case .seravek: return .default
        }
    }
    
    nonisolated func uiFont(size: CGFloat, bold: Bool = false) -> UIFont {
        switch self {
        case .system:
            let descriptor = UIFont.systemFont(ofSize: size).fontDescriptor.withDesign(.default) ?? UIFont.systemFont(ofSize: size).fontDescriptor
            return UIFont(descriptor: bold ? (descriptor.withSymbolicTraits(.traitBold) ?? descriptor) : descriptor, size: size)
            
        case .newYork:
            let descriptor = UIFont.systemFont(ofSize: size).fontDescriptor.withDesign(.serif) ?? UIFont.systemFont(ofSize: size).fontDescriptor
            return UIFont(descriptor: bold ? (descriptor.withSymbolicTraits(.traitBold) ?? descriptor) : descriptor, size: size)
            
        case .georgia, .palatino, .charter, .literata, .iowan, .baskerville, .seravek:
            if let family = fontFamily, let font = UIFont(name: bold ? "\(family)-Bold" : family, size: size) {
                return font
            }
            
            // Final fallback to system serif if specific font fails
            let descriptor = UIFont.systemFont(ofSize: size).fontDescriptor.withDesign(.serif) ?? UIFont.systemFont(ofSize: size).fontDescriptor
            return UIFont(descriptor: bold ? (descriptor.withSymbolicTraits(.traitBold) ?? descriptor) : descriptor, size: size)
        }
    }
}

enum ReaderTheme: String, CaseIterable, Identifiable, Sendable {
    case white, paper, sepia, solarized, nord, dark, black
    
    var id: String { rawValue }
    
    var backgroundColor: Color {
        switch self {
        case .white: return Color.white
        case .paper: return Color(red: 0.96, green: 0.96, blue: 0.94)
        case .sepia: return Color(red: 0.95, green: 0.92, blue: 0.88)
        case .solarized: return Color(red: 0.0, green: 0.169, blue: 0.212)
        case .nord: return Color(red: 0.18, green: 0.20, blue: 0.25)
        case .dark: return Color(red: 0.18, green: 0.18, blue: 0.20)
        case .black: return Color.black
        }
    }
    
    var textColor: Color {
        switch self {
        case .white, .paper, .sepia: return Color(red: 0.1, green: 0.1, blue: 0.1)
        case .solarized: return Color(red: 0.514, green: 0.580, blue: 0.588)
        case .nord: return Color(red: 0.847, green: 0.871, blue: 0.914)
        case .dark, .black: return Color(red: 0.85, green: 0.85, blue: 0.85)
        }
    }
    
    var colorScheme: ColorScheme {
        switch self {
        case .white, .paper, .sepia: return .light
        case .solarized, .nord, .dark, .black: return .dark
        }
    }
    
    var secondaryTextColor: Color {
        textColor.opacity(0.6)
    }
    
    var tintColor: Color {
        switch self {
        case .sepia: return .brown
        case .solarized: return Color(red: 0.149, green: 0.545, blue: 0.824)
        case .nord: return Color(red: 0.533, green: 0.753, blue: 0.816)
        case .dark, .black: return .white
        default: return .blue
        }
    }
    
    nonisolated var uiTextColor: UIColor {
        switch self {
        case .white, .paper, .sepia: return UIColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1)
        case .solarized: return UIColor(red: 0.514, green: 0.580, blue: 0.588, alpha: 1)
        case .nord: return UIColor(red: 0.847, green: 0.871, blue: 0.914, alpha: 1)
        case .dark, .black: return UIColor(red: 0.85, green: 0.85, blue: 0.85, alpha: 1)
        }
    }
    
    nonisolated var uiTintColor: UIColor {
        switch self {
        case .sepia: return .brown
        case .solarized: return UIColor(red: 0.149, green: 0.545, blue: 0.824, alpha: 1)
        case .nord: return UIColor(red: 0.533, green: 0.753, blue: 0.816, alpha: 1)
        case .dark, .black: return .white
        default: return .systemBlue
        }
    }
    
    static let horizontalPadding: CGFloat = 20
    static let verticalPadding: CGFloat = 20
    static var defaultContentInsets: UIEdgeInsets {
        UIEdgeInsets(top: 40, left: horizontalPadding, bottom: 40, right: horizontalPadding)
    }
}

extension NSAttributedString.Key {
    nonisolated static let paragraphId = NSAttributedString.Key("AiReader.ParagraphId")
    nonisolated static let isTranslated = NSAttributedString.Key("AiReader.IsTranslated")
    nonisolated static let glossaryTerm = NSAttributedString.Key("AiReader.GlossaryTerm")
    nonisolated static let footnoteId = NSAttributedString.Key("AiReader.FootnoteId")
    nonisolated static let searchHighlight = NSAttributedString.Key("AiReader.SearchHighlight")
}

struct CoverGradient {
    private static let palettes: [(primary: Color, secondary: Color, accent: Color)] = [
        (Color(red: 0.12, green: 0.16, blue: 0.42), Color(red: 0.08, green: 0.38, blue: 0.52), Color(red: 0.18, green: 0.58, blue: 0.72)),
        (Color(red: 0.85, green: 0.35, blue: 0.25), Color(red: 0.95, green: 0.55, blue: 0.35), Color(red: 0.98, green: 0.75, blue: 0.45)),
        (Color(red: 0.08, green: 0.22, blue: 0.18), Color(red: 0.15, green: 0.42, blue: 0.32), Color(red: 0.25, green: 0.58, blue: 0.45)),
        (Color(red: 0.28, green: 0.12, blue: 0.42), Color(red: 0.48, green: 0.22, blue: 0.58), Color(red: 0.68, green: 0.38, blue: 0.72)),
        (Color(red: 0.08, green: 0.12, blue: 0.28), Color(red: 0.18, green: 0.25, blue: 0.48), Color(red: 0.35, green: 0.45, blue: 0.68)),
        (Color(red: 0.35, green: 0.22, blue: 0.15), Color(red: 0.55, green: 0.38, blue: 0.25), Color(red: 0.72, green: 0.52, blue: 0.38)),
        (Color(red: 0.45, green: 0.55, blue: 0.65), Color(red: 0.65, green: 0.75, blue: 0.82), Color(red: 0.85, green: 0.88, blue: 0.92)),
        (Color(red: 0.52, green: 0.28, blue: 0.32), Color(red: 0.72, green: 0.45, blue: 0.48), Color(red: 0.88, green: 0.68, blue: 0.65))
    ]
    
    static func generate(for book: Book) -> (start: Color, end: Color) {
        let palette = getPalette(for: book)
        return (palette.primary, palette.secondary)
    }
    
    static func getPalette(for book: Book) -> (primary: Color, secondary: Color, accent: Color) {
        let combinedString = book.title + book.author
        let stableHash = combinedString.utf8.reduce(0) { $0 &+ Int($1) }
        let index = abs(stableHash) % palettes.count
        return palettes[index]
    }
}

