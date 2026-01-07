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
    
    // Simple in-memory cache with limit
    private var cache: [CacheKey: [Page]] = [:]
    private var cacheKeys: [CacheKey] = []
    private let maxCacheSize = 5
    
    func paginate(
        content: BookContent,
        bookId: UUID,
        size: CGSize,
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double
    ) -> [Page] {
        
        // Settings
        let availableWidth = size.width - 40 
        
        let key = CacheKey(
            bookId: bookId,
            width: availableWidth, // Use actual content width for key to be more precise
            height: size.height,
            fontSize: fontSize,
            fontDesign: fontDesign.rawValue,
            lineSpacing: lineSpacing,
            paragraphSpacing: paragraphSpacing
        )
        
        if let cached = cache[key] {
            // Update LRU pos (move to end)
            if let idx = cacheKeys.firstIndex(of: key) {
                cacheKeys.remove(at: idx)
                cacheKeys.append(key)
            }
            return cached
        } 
        
        // Vertical padding: 30 (Top) + 20 (Bottom Area) = 50
        // We use minimal margins to fill the screen better.
        let availableHeight = size.height - 50
        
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
                let isHeader = paragraph.type == .header
                let remainingSpace = availableHeight - currentY
                
                if isHeader && remainingSpace < availableHeight * 0.25 {
                    finishPage(endParaIndex: index - 1)
                    startParaIndex = index
                    
                    currentPageItems.append(PageItem(
                         id: UUID(),
                         paragraphId: paragraph.id,
                         type: paragraph.type,
                         content: paragraph.content
                    ))
                    currentY += itemHeight
                } else {
                    currentPageItems.append(PageItem(
                         id: UUID(),
                         paragraphId: paragraph.id,
                         type: paragraph.type,
                         content: paragraph.content
                    ))
                    currentY += itemHeight
                }
                
            } else {
                // If header, just push to next page entirely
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
                let remainingHeight = availableHeight - currentY
                
                if remainingHeight < 20 { 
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
                
                let path = CGPath(rect: CGRect(x: 0, y: 0, width: availableWidth, height: remainingHeight), transform: nil)
                let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: 0), path, nil)
                let visibleRange = CTFrameGetVisibleStringRange(frame)
                
                let splitIndex = visibleRange.length
                
                if splitIndex == 0 {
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
                
                let nsString = paragraph.content as NSString
                let safeLength = min(splitIndex, nsString.length)
                let part1 = nsString.substring(to: safeLength)
                
                currentPageItems.append(PageItem(
                     id: UUID(),
                     paragraphId: paragraph.id,
                     type: paragraph.type,
                     content: part1
                ))
                finishPage(endParaIndex: index) 
                
                startParaIndex = index
                
                var remainderStart = safeLength
                while remainderStart < nsString.length {
                    let remainingString = nsString.substring(from: remainderStart)
                    let remAttrString = NSAttributedString(string: remainingString, attributes: attributes)
                    let remFramesetter = CTFramesetterCreateWithAttributedString(remAttrString)
                    
                    let remSize = CTFramesetterSuggestFrameSizeWithConstraints(
                        remFramesetter,
                        CFRange(location: 0, length: 0),
                        nil,
                        CGSize(width: availableWidth, height: CGFloat.greatestFiniteMagnitude),
                        nil
                    )
                    
                    if remSize.height <= availableHeight {
                        currentPageItems.append(PageItem(
                             id: UUID(),
                             paragraphId: paragraph.id,
                             type: paragraph.type,
                             content: remainingString
                        ))
                        currentY = remSize.height + paragraphSpacing
                        break
                    } else {
                        let fullPagePath = CGPath(rect: CGRect(x: 0, y: 0, width: availableWidth, height: availableHeight), transform: nil)
                        let fullPageFrame = CTFramesetterCreateFrame(remFramesetter, CFRange(location: 0, length: 0), fullPagePath, nil)
                        let fullPageRange = CTFrameGetVisibleStringRange(fullPageFrame)
                        
                         let chunkLen = fullPageRange.length
                         if chunkLen == 0 { break } 
                         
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
        
        if !currentPageItems.isEmpty {
            finishPage(endParaIndex: content.paragraphs.count - 1)
        }
        
        // Cache Result
        if cache.count >= maxCacheSize {
            if let oldKey = cacheKeys.first {
                cache.removeValue(forKey: oldKey)
                cacheKeys.removeFirst()
            }
        }
        cache[key] = pages
        cacheKeys.append(key)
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
    nonisolated func withWeight(_ weight: UIFont.Weight) -> UIFont {
        var attributes = fontDescriptor.fontAttributes
        var traits = (attributes[.traits] as? [UIFontDescriptor.TraitKey: Any]) ?? [:]
        
        traits[.weight] = weight
        attributes[.traits] = traits
        
        let descriptor = UIFontDescriptor(fontAttributes: attributes)
        return UIFont(descriptor: descriptor, size: pointSize)
    }
}
