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
    static func generate(for book: Book) -> (start: Color, end: Color) {
        // Используем стабильный алгоритм хеширования на основе UTF-8 байтов
        let stableHash = book.title.utf8.reduce(0) { $0 + Int($1) }
        let index = stableHash % 6
        
        // Возвращаем градиент в зависимости от индекса
        switch index {
        case 0:
            return (Color.blue.opacity(0.6), Color.purple.opacity(0.6))
        case 1:
            return (Color.green.opacity(0.6), Color.teal.opacity(0.6))
        case 2:
            return (Color.orange.opacity(0.6), Color.red.opacity(0.6))
        case 3:
            return (Color.pink.opacity(0.6), Color.purple.opacity(0.6))
        case 4:
            return (Color.cyan.opacity(0.6), Color.blue.opacity(0.6))
        default:
            return (Color.mint.opacity(0.6), Color.green.opacity(0.6))
        }
    }
}

// MARK: - Library State
struct LibraryState {
    var books: [Book] = []
    var isLoading: Bool = false
    var errorMessage: String? = nil
}