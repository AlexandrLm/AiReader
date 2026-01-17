import Foundation
import UIKit

struct RenderPage: Identifiable {
    let id: Int
    let range: NSRange
    let textStorage: NSTextStorage
    
    let contentInsets: UIEdgeInsets
    
    let startParagraphIndex: Int
    let endParagraphIndex: Int
}
