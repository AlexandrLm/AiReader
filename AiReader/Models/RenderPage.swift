import Foundation
import UIKit

/// Represents a single page in paged reading mode.
/// Uses range-based access to shared NSTextStorage (stored in ReaderViewModel)
/// for memory efficiency - no per-page duplication.
struct RenderPage: Identifiable {
    let id: Int
    let range: NSRange
    
    let contentInsets: UIEdgeInsets
    
    let startParagraphIndex: Int
    let endParagraphIndex: Int
}
