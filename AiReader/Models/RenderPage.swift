import Foundation
import UIKit

struct RenderPage: Identifiable {
    let id: Int
    let range: NSRange
    let textStorage: NSTextStorage
    
    // Unique version for detecting stale pages during layout updates
    let version: UUID = UUID()
    
    let contentInsets: UIEdgeInsets
    
    let startParagraphIndex: Int
    let endParagraphIndex: Int
}
