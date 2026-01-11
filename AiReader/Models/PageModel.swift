import Foundation
import CoreGraphics

struct Page: Identifiable, Equatable {
    let id: UUID
    let index: Int
    var items: [PageItem]
    
    var startParagraphIndex: Int
    var endParagraphIndex: Int
    
    static func == (lhs: Page, rhs: Page) -> Bool {
        lhs.id == rhs.id
    }
}

struct PageItem: Identifiable, Equatable {
    let id: UUID
    let paragraphId: UUID
    let type: ParagraphType
    let content: String
}
