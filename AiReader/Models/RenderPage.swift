//
//  RenderPage.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import Foundation
import UIKit

/// Represents a single page of text laid out by TextKit
struct RenderPage: Identifiable {
    let id: Int // Page index
    let range: NSRange
    let textStorage: NSTextStorage
    let textContainer: NSTextContainer
    
    // Layout info
    let contentInsets: UIEdgeInsets
    
    // Metadata for navigation and progress
    let startParagraphIndex: Int
    let endParagraphIndex: Int
}
