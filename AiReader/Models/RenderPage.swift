import Foundation
import UIKit

/// Represents a single page in paged reading mode.
/// Uses range-based access to shared NSTextStorage (stored in ReaderViewModel)
/// for memory efficiency - no per-page duplication.
struct RenderPage: Identifiable, Codable {
    let id: Int
    let range: NSRange
    
    let contentInsets: UIEdgeInsets
    
    let startParagraphIndex: Int
    let endParagraphIndex: Int
    
    enum CodingKeys: String, CodingKey {
        case id, rangeLocation, rangeLength, contentInsetsTop, contentInsetsLeft, contentInsetsBottom, contentInsetsRight, startParagraphIndex, endParagraphIndex
    }
    
    init(id: Int, range: NSRange, contentInsets: UIEdgeInsets, startParagraphIndex: Int, endParagraphIndex: Int) {
        self.id = id
        self.range = range
        self.contentInsets = contentInsets
        self.startParagraphIndex = startParagraphIndex
        self.endParagraphIndex = endParagraphIndex
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        let location = try container.decode(Int.self, forKey: .rangeLocation)
        let length = try container.decode(Int.self, forKey: .rangeLength)
        self.range = NSRange(location: location, length: length)
        
        let top = try container.decode(CGFloat.self, forKey: .contentInsetsTop)
        let left = try container.decode(CGFloat.self, forKey: .contentInsetsLeft)
        let bottom = try container.decode(CGFloat.self, forKey: .contentInsetsBottom)
        let right = try container.decode(CGFloat.self, forKey: .contentInsetsRight)
        self.contentInsets = UIEdgeInsets(top: top, left: left, bottom: bottom, right: right)
        
        self.startParagraphIndex = try container.decode(Int.self, forKey: .startParagraphIndex)
        self.endParagraphIndex = try container.decode(Int.self, forKey: .endParagraphIndex)
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(range.location, forKey: .rangeLocation)
        try container.encode(range.length, forKey: .rangeLength)
        try container.encode(contentInsets.top, forKey: .contentInsetsTop)
        try container.encode(contentInsets.left, forKey: .contentInsetsLeft)
        try container.encode(contentInsets.bottom, forKey: .contentInsetsBottom)
        try container.encode(contentInsets.right, forKey: .contentInsetsRight)
        try container.encode(startParagraphIndex, forKey: .startParagraphIndex)
        try container.encode(endParagraphIndex, forKey: .endParagraphIndex)
    }
}
