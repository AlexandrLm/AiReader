//
//  TextLayoutEngine.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import UIKit
import SwiftUI

// MARK: - Custom Attributes
extension NSAttributedString.Key {
    nonisolated(unsafe) static let paragraphId = NSAttributedString.Key("AiReader.ParagraphId")
}

actor TextLayoutEngine {
    
    // MARK: - Layout Result
    struct LayoutResult {
        let textStorage: NSTextStorage
        let pages: [RenderPage]
    }
    
    // MARK: - Layout Logic
    
    func layoutBook(
        content: BookContent,
        settings: ReaderSettings,
        theme: ReaderTheme,
        pageSize: CGSize,
        safeAreaInsets: UIEdgeInsets = .zero
    ) -> LayoutResult {
        
        // 1. Construct the complete attributed string
        let (fullText, paragraphIndexMap) = constructAttributedText(from: content, settings: settings, theme: theme)
        let textStorage = NSTextStorage(attributedString: fullText)
        
        // 2. Setup LayoutManager
        let layoutManager = NSLayoutManager()
        textStorage.addLayoutManager(layoutManager)
        
        // 3. Paginate
        // Calculate available size
        let horizontalPadding: CGFloat = 20
        let verticalPadding: CGFloat = 20
        
        // Ensure we have reasonable dimensions to avoid infinite loops or crashes
        let contentWidth = max(pageSize.width - safeAreaInsets.left - safeAreaInsets.right - (horizontalPadding * 2), 100)
        let contentHeight = max(pageSize.height - safeAreaInsets.top - safeAreaInsets.bottom - (verticalPadding * 2), 100)
        
        let contentSize = CGSize(width: contentWidth, height: contentHeight)
        let contentInsets = UIEdgeInsets(
            top: safeAreaInsets.top + verticalPadding,
            left: safeAreaInsets.left + horizontalPadding,
            bottom: safeAreaInsets.bottom + verticalPadding,
            right: safeAreaInsets.right + horizontalPadding
        )
        
        var pages: [RenderPage] = []
        // glyphRange remove

        var pageIndex = 0
        
        // Force layout
        var currentLocation = 0
        let totalLength = textStorage.length
        
        while currentLocation < totalLength {
            // Create a new container for this page
            let textContainer = NSTextContainer(size: contentSize)
            textContainer.lineFragmentPadding = 0
            textContainer.maximumNumberOfLines = 0
            textContainer.lineBreakMode = .byWordWrapping
            
            layoutManager.addTextContainer(textContainer)
            
            // LayoutManager fills the container
            // We need to check the range that fit into this container
            let range = layoutManager.glyphRange(for: textContainer)
            
            // If for some reason we made no progress, break to avoid infinite loop
            if range.length == 0 {
                break
            }
            
            // Determine start/end paragraph indices
            // We look up the .paragraphId attribute at the start and end of the range
            let startId = textStorage.attribute(.paragraphId, at: range.location, effectiveRange: nil) as? UUID
            let endId = textStorage.attribute(.paragraphId, at: max(range.upperBound - 1, range.location), effectiveRange: nil) as? UUID
            
            // Map UUID to index using content
            // Optimization: create a lookup map once outside if needed, or just finding index is okay for now (O(N) * P is acceptable for background)
            // But better: construct a map [UUID: Int] outside the loop
            
            let startIdx = startId.flatMap { paragraphIndexMap[$0] } ?? 0
            let endIdx = endId.flatMap { paragraphIndexMap[$0] } ?? 0
            
            pages.append(RenderPage(
                id: pageIndex,
                range: range,
                textStorage: textStorage,
                textContainer: textContainer,
                contentInsets: contentInsets,
                startParagraphIndex: startIdx,
                endParagraphIndex: endIdx
            ))
            
            currentLocation = range.upperBound
            pageIndex += 1
        }
        
        return LayoutResult(textStorage: textStorage, pages: pages)
    }
    
    // MARK: - Helper Construction
    
    private func constructAttributedText(from content: BookContent, settings: ReaderSettings, theme: ReaderTheme) -> (NSAttributedString, [UUID: Int]) {
        let result = NSMutableAttributedString()
        var indexMap: [UUID: Int] = [:]
        
        for (index, paragraph) in content.paragraphs.enumerated() {
            indexMap[paragraph.id] = index
            // startLocation removed
            
            // Create refined styling
            var paraString: NSMutableAttributedString
            
            switch paragraph.type {
            case .header:
                paraString = makeHeaderAttrString(paragraph.content, settings: settings, theme: theme)
            case .subtitle:
                paraString = makeSubtitleAttrString(paragraph.content, settings: settings, theme: theme)
            case .text:
                paraString = makeBodyAttrString(paragraph.content, settings: settings, theme: theme)
            }
            
            // Add custom attribute for identification
            paraString.addAttribute(.paragraphId, value: paragraph.id, range: NSRange(location: 0, length: paraString.length))
            
            // Append
            result.append(paraString)
            
            // Append spacing (newline) if not the last one, or use paragraph spacing in attributes
            // Using actual newlines makes it easier for TextKit to break lines naturally?
            // Actually, we should rely on NSParagraphStyle.paragraphSpacing.
            // But we need a newline character to separate paragraphs safely in the storage so they don't merge?
            // Yes, standard practice is to separate paragraphs by \n and apply attributes.
            
            let separator = NSAttributedString(string: "\n", attributes: paraString.attributes(at: 0, effectiveRange: nil))
            result.append(separator)
        }
        
        return (result, indexMap)
    }
    
    private func getFont(settings: ReaderSettings, size: CGFloat, bold: Bool = false) -> UIFont {
        // Convert SwiftUI Font.Design to UIFontDescriptor.SystemDesign
        let systemDesign: UIFontDescriptor.SystemDesign
        switch settings.fontDesign.design {
        case .serif: systemDesign = .serif
        case .rounded: systemDesign = .rounded
        case .monospaced: systemDesign = .monospaced
        default: systemDesign = .default
        }
        
        var descriptor = UIFont.systemFont(ofSize: size).fontDescriptor.withDesign(systemDesign) ?? UIFont.systemFont(ofSize: size).fontDescriptor
        
        if bold {
            descriptor = descriptor.withSymbolicTraits(.traitBold) ?? descriptor
        }
        
        return UIFont(descriptor: descriptor, size: size)
    }
    
    private func makeHeaderAttrString(_ text: String, settings: ReaderSettings, theme: ReaderTheme) -> NSMutableAttributedString {
        let font = getFont(settings: settings, size: settings.fontSize * 1.5, bold: true)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        paragraphStyle.paragraphSpacing = settings.paragraphSpacing
        paragraphStyle.lineHeightMultiple = 1.2
        
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UIColor(theme.textColor),
            .paragraphStyle: paragraphStyle
        ]
        
        return NSMutableAttributedString(string: text, attributes: attrs)
    }
    
    private func makeSubtitleAttrString(_ text: String, settings: ReaderSettings, theme: ReaderTheme) -> NSMutableAttributedString {
        let font = getFont(settings: settings, size: settings.fontSize * 1.2, bold: true)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        paragraphStyle.paragraphSpacing = settings.paragraphSpacing
        paragraphStyle.lineHeightMultiple = 1.1
        
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UIColor(theme.textColor).withAlphaComponent(0.8),
            .paragraphStyle: paragraphStyle
        ]
        
        return NSMutableAttributedString(string: text, attributes: attrs)
    }
    
    private func makeBodyAttrString(_ text: String, settings: ReaderSettings, theme: ReaderTheme) -> NSMutableAttributedString {
        let font = getFont(settings: settings, size: settings.fontSize, bold: false)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .justified
        paragraphStyle.firstLineHeadIndent = settings.fontSize * 1.5 // Indentation
        paragraphStyle.paragraphSpacing = settings.paragraphSpacing
        paragraphStyle.lineHeightMultiple = 1.0
        paragraphStyle.lineSpacing = settings.lineSpacing
        paragraphStyle.hyphenationFactor = 1.0 // Enable hyphenation
        
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UIColor(theme.textColor),
            .paragraphStyle: paragraphStyle
        ]
        
        return NSMutableAttributedString(string: text, attributes: attrs)
    }
}
