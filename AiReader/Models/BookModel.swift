//
//  BookModel.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/02.
//

import Foundation
import SwiftUI

// Book, Paragraph, Chapter, BookContent models have been moved to DomainModels.swift to avoid concurrency isolation issues.

// MARK: - Reader Font Design
enum ReaderFont: String, CaseIterable, Identifiable {
    case system = "System"
    case serif = "New York"
    case rounded = "Rounded"
    
    var id: String { rawValue }
    
    var design: Font.Design {
        switch self {
        case .system: return .default
        case .serif: return .serif
        case .rounded: return .rounded
        }
    }
}

// MARK: - Reader Theme (Modern Apple Style)
enum ReaderTheme: String, CaseIterable, Identifiable, Sendable {
    case white, paper, sepia, solarized, nord, dark, black
    
    var id: String { rawValue }
    
    var backgroundColor: Color {
        switch self {
        case .white: return Color.white
        case .paper: return Color(red: 0.96, green: 0.96, blue: 0.94)
        case .sepia: return Color(red: 0.95, green: 0.92, blue: 0.88)
        case .solarized: return Color(red: 0.0, green: 0.169, blue: 0.212) // Solarized Dark
        case .nord: return Color(red: 0.18, green: 0.20, blue: 0.25) // Nord Night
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
    
    var tintColor: Color {
        switch self {
        case .sepia: return .brown
        case .solarized: return Color(red: 0.149, green: 0.545, blue: 0.824)
        case .nord: return Color(red: 0.533, green: 0.753, blue: 0.816)
        case .dark, .black: return .white
        default: return .blue
        }
    }
    
    var iconName: String {
        switch self {
        case .white: return "circle.fill"
        case .paper: return "doc.fill"
        case .sepia: return "cup.and.saucer.fill"
        case .solarized: return "sun.max.fill"
        case .nord: return "snow"
        case .dark: return "moon.fill"
        case .black: return "circle.inset.filled"
        }
    }
    
    // MARK: - Layout Constants
    /// Horizontal padding for text content
    static let horizontalPadding: CGFloat = 20
    /// Vertical padding for text content
    static let verticalPadding: CGFloat = 20
    /// Default content insets for reader views
    static var defaultContentInsets: UIEdgeInsets {
        UIEdgeInsets(top: 40, left: horizontalPadding, bottom: 40, right: horizontalPadding)
    }
}

// MARK: - Cover Gradient Generator
struct CoverGradient {
    
    /// Premium color palettes for fallback covers
    private static let palettes: [(primary: Color, secondary: Color, accent: Color)] = [
        // Deep Ocean
        (Color(red: 0.12, green: 0.16, blue: 0.42), Color(red: 0.08, green: 0.38, blue: 0.52), Color(red: 0.18, green: 0.58, blue: 0.72)),
        // Sunset Warmth
        (Color(red: 0.85, green: 0.35, blue: 0.25), Color(red: 0.95, green: 0.55, blue: 0.35), Color(red: 0.98, green: 0.75, blue: 0.45)),
        // Forest Night
        (Color(red: 0.08, green: 0.22, blue: 0.18), Color(red: 0.15, green: 0.42, blue: 0.32), Color(red: 0.25, green: 0.58, blue: 0.45)),
        // Royal Purple
        (Color(red: 0.28, green: 0.12, blue: 0.42), Color(red: 0.48, green: 0.22, blue: 0.58), Color(red: 0.68, green: 0.38, blue: 0.72)),
        // Midnight Blue
        (Color(red: 0.08, green: 0.12, blue: 0.28), Color(red: 0.18, green: 0.25, blue: 0.48), Color(red: 0.35, green: 0.45, blue: 0.68)),
        // Warm Earth
        (Color(red: 0.35, green: 0.22, blue: 0.15), Color(red: 0.55, green: 0.38, blue: 0.25), Color(red: 0.72, green: 0.52, blue: 0.38)),
        // Arctic Dawn
        (Color(red: 0.45, green: 0.55, blue: 0.65), Color(red: 0.65, green: 0.75, blue: 0.82), Color(red: 0.85, green: 0.88, blue: 0.92)),
        // Rose Gold
        (Color(red: 0.52, green: 0.28, blue: 0.32), Color(red: 0.72, green: 0.45, blue: 0.48), Color(red: 0.88, green: 0.68, blue: 0.65))
    ]
    
    static func generate(for book: Book) -> (start: Color, end: Color) {
        let palette = getPalette(for: book)
        return (palette.primary, palette.secondary)
    }
    
    /// Returns full palette (primary, secondary, accent) for advanced gradients
    static func getPalette(for book: Book) -> (primary: Color, secondary: Color, accent: Color) {
        // Стабильный хеш на основе названия и автора
        let combinedString = book.title + book.author
        let stableHash = combinedString.utf8.reduce(0) { $0 &+ Int($1) }
        let index = abs(stableHash) % palettes.count
        return palettes[index]
    }
}

// MARK: - Library State
struct LibraryState {
    var books: [Book] = []
    var isLoading: Bool = false
    var errorMessage: String? = nil
}