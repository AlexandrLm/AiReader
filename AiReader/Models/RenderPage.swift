//
//  RenderPage.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import Foundation
import UIKit

/// Represents a single page of text for paged reading mode
struct RenderPage: Identifiable {
    let id: Int // Page index
    let range: NSRange // Character range (not glyph range) for this page
    let textStorage: NSTextStorage
    
    // MARK: - Version tracking (NEW)
    /// Unique version identifier for detecting stale pages.
    /// Used instead of identity comparison (===) which can fail due to memory reuse.
    let version: UUID = UUID()
    
    // Layout info
    let contentInsets: UIEdgeInsets
    
    // Metadata for navigation and progress
    let startParagraphIndex: Int
    let endParagraphIndex: Int
}
