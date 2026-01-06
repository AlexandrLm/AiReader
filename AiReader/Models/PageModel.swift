//
//  PageModel.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/06.
//

import Foundation
import CoreGraphics

// MARK: - Page Model
struct Page: Identifiable, Equatable {
    let id: UUID
    let index: Int
    var items: [PageItem]
    
    // Helps identify which paragraph range this page covers (for progress tracking)
    var startParagraphIndex: Int
    var endParagraphIndex: Int
    
    static func == (lhs: Page, rhs: Page) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Page Item Model
struct PageItem: Identifiable, Equatable {
    let id: UUID
    let paragraphId: UUID
    let type: ParagraphType
    let content: String
    
    // Layout info if needed (optional)
    // var frame: CGRect? 
}
