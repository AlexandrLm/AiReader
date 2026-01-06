//
//  PaginationService.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/06.
//

import UIKit
import CoreText
import SwiftUI

actor PaginationService {
    
    // Cache key to avoid recalculating if nothing changed
    struct CacheKey: Hashable {
        let bookId: UUID
        let width: CGFloat
        let height: CGFloat
        let fontSize: Double
        let fontDesign: String
        let lineSpacing: Double
        let paragraphSpacing: Double
    }
    
    // Simple in-memory cache
    private var cache: [CacheKey: [Page]] = [:]
    
    func paginate(
        content: BookContent,
        bookId: UUID,
        size: CGSize,
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double
    ) -> [Page] {
        
        let key = CacheKey(
            bookId: bookId,
            width: size.width,
            height: size.height,
            fontSize: fontSize,
            fontDesign: fontDesign.rawValue,
            lineSpacing: lineSpacing,
            paragraphSpacing: paragraphSpacing
        )
        
        if let cached = cache[key] {
            return cached
        }
        
        // Settings
        // Use slight padding for calculation safety
        let availableWidth = size.width - 40 
        
        // SAFETY FACTOR: We multiply height by 0.85 to leave room for translation expansion 
        // (Russian is typically ~15-20% longer than English).
        // Base padding: 120 (Top + Bottom + Page Number)
        // Effective used height = (Height - 120) * 0.85
        let availableHeight = (size.height - 120) * 0.85
        
        var pages: [Page] = []
        var currentPageItems: [PageItem] = []
        var currentY: CGFloat = 0
        var pageIndex = 0
        
        var startParaIndex = 0
        
        // Helper to finalize a page
        func finishPage(endParaIndex: Int) {
            let page = Page(
                id: UUID(),
                index: pageIndex,
                items: currentPageItems,
                startParagraphIndex: startParaIndex, // Approx
                endParagraphIndex: endParaIndex
            )
            pages.append(page)
            pageIndex += 1
            currentPageItems = []
            currentY = 0
            
            // Next page starts from next item, update this later
            // logic is slightly complex because we might split a paragraph
        }
        
        // Loop through paragraphs
        for (index, paragraph) in content.paragraphs.enumerated() {
            if currentPageItems.isEmpty {
                startParaIndex = index
            }
            
            // 1. Prepare Attributes
            let font = getUIFont(size: fontSize, design: fontDesign, type: paragraph.type)
            let paraStyle = NSMutableParagraphStyle()
            paraStyle.lineSpacing = lineSpacing
            paraStyle.alignment = paragraph.type == .header ? .center : .justified
            paraStyle.lineBreakMode = .byWordWrapping
            
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .paragraphStyle: paraStyle
            ]
            
            let attributedString = NSAttributedString(string: paragraph.content, attributes: attributes)
            
            // 2. Measure Height required
            let framesetter = CTFramesetterCreateWithAttributedString(attributedString)
            let suggestedSize = CTFramesetterSuggestFrameSizeWithConstraints(
                framesetter,
                CFRange(location: 0, length: 0),
                nil,
                CGSize(width: availableWidth, height: CGFloat.greatestFiniteMagnitude),
                nil
            )
            
            let extraSpacing = (paragraph.type == .header) ? 40.0 : paragraphSpacing
            let itemHeight = suggestedSize.height + extraSpacing
            
            // 3. Check if fits
            if currentY + itemHeight <= availableHeight {
                // Determine if this is a header and if it fits nicely
                // If it's a header and we are at the bottom of page (e.g. < 20% left), maybe push to next page?
                let isHeader = paragraph.type == .header
                let remainingSpace = availableHeight - currentY
                
                if isHeader && remainingSpace < availableHeight * 0.25 {
                    // Push header to next page
                    finishPage(endParaIndex: index - 1)
                    startParaIndex = index
                    
                    // Add to new page
                    currentPageItems.append(PageItem(
                         id: UUID(),
                         paragraphId: paragraph.id,
                         type: paragraph.type,
                         content: paragraph.content
                    ))
                    currentY += itemHeight
                } else {
                    // Regular add
                    currentPageItems.append(PageItem(
                         id: UUID(),
                         paragraphId: paragraph.id,
                         type: paragraph.type,
                         content: paragraph.content
                    ))
                    currentY += itemHeight
                }
                
            } else {
                // Does NOT fit. Need to split?
                
                // If header, just push to next page entirely (don't split headers)
                if paragraph.type == .header || paragraph.type == .subtitle {
                    finishPage(endParaIndex: index - 1)
                    startParaIndex = index
                    
                    currentPageItems.append(PageItem(
                         id: UUID(),
                         paragraphId: paragraph.id,
                         type: paragraph.type,
                         content: paragraph.content
                    ))
                    currentY = itemHeight
                    continue 
                }
                
                // For text, we split
                // Remaining height on this page
                let remainingHeight = availableHeight - currentY
                
                // Careful: if remaining height is tiny, just skip to next page
                if remainingHeight < 20 { 
                    finishPage(endParaIndex: index - 1)
                    startParaIndex = index
                    // Retry adding whole
                    currentPageItems.append(PageItem(
                         id: UUID(),
                         paragraphId: paragraph.id,
                         type: paragraph.type,
                         content: paragraph.content
                    ))
                    currentY = itemHeight
                    continue
                }
                
                // Calculate how much text fits in remainingHeight
                let path = CGPath(rect: CGRect(x: 0, y: 0, width: availableWidth, height: remainingHeight), transform: nil)
                let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), path, nil)
                let visibleRange = CTFrameGetVisibleStringRange(frame)
                
                let splitIndex = visibleRange.length
                
                // If splitIndex == 0, unexpected but move to next page
                if splitIndex == 0 {
                    finishPage(endParaIndex: index - 1)
                    startParaIndex = index
                    // ... same retry logic ...
                     currentPageItems.append(PageItem(
                         id: UUID(),
                         paragraphId: paragraph.id,
                         type: paragraph.type,
                         content: paragraph.content
                    ))
                    currentY = itemHeight
                    continue
                }
                
                // Take first part
                let nsString = paragraph.content as NSString
                // Safe check
                let safeLength = min(splitIndex, nsString.length)
                let part1 = nsString.substring(to: safeLength)
                
                // Add part 1 to current page
                currentPageItems.append(PageItem(
                     id: UUID(),
                     paragraphId: paragraph.id,
                     type: paragraph.type,
                     content: part1
                ))
                finishPage(endParaIndex: index) // Partially index
                
                // Process Remainder loop
                startParaIndex = index
                
                var remainderStart = safeLength
                while remainderStart < nsString.length {
                    let remainingString = nsString.substring(from: remainderStart)
                    
                    // Measure remainder
                     let remAttrString = NSAttributedString(string: remainingString, attributes: attributes)
                     let remFramesetter = CTFramesetterCreateWithAttributedString(remAttrString)
                     
                     // Check if it fits in a WHOLE new page
                     let remSize = CTFramesetterSuggestFrameSizeWithConstraints(
                        remFramesetter,
                        CFRange(location: 0, length: 0),
                        nil,
                        CGSize(width: availableWidth, height: CGFloat.greatestFiniteMagnitude),
                        nil
                    )
                    
                    if remSize.height <= availableHeight {
                        // Fits completely
                        currentPageItems.append(PageItem(
                             id: UUID(),
                             paragraphId: paragraph.id,
                             type: paragraph.type,
                             content: remainingString
                        ))
                        currentY = remSize.height + paragraphSpacing
                        break
                    } else {
                        // Still too big, cut another page chunk
                        let fullPagePath = CGPath(rect: CGRect(x: 0, y: 0, width: availableWidth, height: availableHeight), transform: nil)
                        let fullPageFrame = CTFramesetterCreateFrame(remFramesetter, CFRange(location: 0, length: 0), fullPagePath, nil)
                        let fullPageRange = CTFrameGetVisibleStringRange(fullPageFrame)
                        
                         let chunkLen = fullPageRange.length
                         if chunkLen == 0 { break } // Safety
                         
                         let chunkStr = (remainingString as NSString).substring(to: chunkLen)
                         
                         currentPageItems.append(PageItem(
                             id: UUID(),
                             paragraphId: paragraph.id,
                             type: paragraph.type,
                             content: chunkStr
                        ))
                        finishPage(endParaIndex: index)
                        startParaIndex = index
                        
                        remainderStart += chunkLen
                    }
                }
            }
        }
        
        // Finalize last page if not empty
        if !currentPageItems.isEmpty {
            finishPage(endParaIndex: content.paragraphs.count - 1)
        }
        
        cache[key] = pages
        return pages
    }
    
    private func getUIFont(size: Double, design: ReaderFont, type: ParagraphType) -> UIFont {
        var baseSize = CGFloat(size)
        var weight: UIFont.Weight = .regular
        
        if type == .header {
            baseSize *= 1.5
            weight = .bold
        } else if type == .subtitle {
            baseSize *= 1.2
            weight = .semibold
        }
        
        switch design {
        case .serif:
            if let descriptor = UIFont.systemFont(ofSize: baseSize).fontDescriptor.withDesign(.serif) {
                return UIFont(descriptor: descriptor, size: baseSize).withWeight(weight)
            }
        case .rounded:
            if let descriptor = UIFont.systemFont(ofSize: baseSize).fontDescriptor.withDesign(.rounded) {
                 return UIFont(descriptor: descriptor, size: baseSize).withWeight(weight)
            }
        case .system:
             return UIFont.systemFont(ofSize: baseSize, weight: weight)
        }
        
        return UIFont.systemFont(ofSize: baseSize, weight: weight)
    }
}

extension UIFont {
    func withWeight(_ weight: UIFont.Weight) -> UIFont {
        var attributes = fontDescriptor.fontAttributes
        var traits = (attributes[.traits] as? [UIFontDescriptor.TraitKey: Any]) ?? [:]
        
        traits[.weight] = weight
        attributes[.traits] = traits
        
        let descriptor = UIFontDescriptor(fontAttributes: attributes)
        return UIFont(descriptor: descriptor, size: pointSize)
    }
}
