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
    
    // MARK: - Layout Result (Legacy for PageViewController)
    struct LayoutResult {
        let textStorage: NSTextStorage
        let pages: [RenderPage]
    }
    
    // MARK: - Layout Result V2 (For UnifiedReaderTextView)
    struct LayoutResultV2 {
        let textStorage: NSTextStorage
        let paragraphRanges: [NSRange] // Character range for each paragraph
        let paragraphIndexMap: [UUID: Int] // Maps paragraph ID to index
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
        layoutManager.allowsNonContiguousLayout = false
        textStorage.addLayoutManager(layoutManager)
        
        // 3. Calculate available size
        let horizontalPadding: CGFloat = 20
        let verticalPadding: CGFloat = 20
        
        let contentWidth = max(pageSize.width - safeAreaInsets.left - safeAreaInsets.right - (horizontalPadding * 2), 100)
        let contentHeight = max(pageSize.height - safeAreaInsets.top - safeAreaInsets.bottom - (verticalPadding * 2), 100)
        
        let contentSize = CGSize(width: contentWidth, height: contentHeight)
        let contentInsets = UIEdgeInsets(
            top: safeAreaInsets.top + verticalPadding,
            left: safeAreaInsets.left + horizontalPadding,
            bottom: safeAreaInsets.bottom + verticalPadding,
            right: safeAreaInsets.right + horizontalPadding
        )
        
        // 4. Create temporary container to calculate total layout
        // First, we need to layout all text to get correct glyph generation
        let measureContainer = NSTextContainer(size: CGSize(width: contentWidth, height: .greatestFiniteMagnitude))
        measureContainer.lineFragmentPadding = 0
        measureContainer.lineBreakMode = .byWordWrapping
        layoutManager.addTextContainer(measureContainer)
        
        // Force complete layout generation
        layoutManager.ensureLayout(for: measureContainer)
        let totalGlyphRange = layoutManager.glyphRange(for: measureContainer)
        
        // Remove measure container
        layoutManager.removeTextContainer(at: 0)
        
        // 5. Paginate using the correctly laid out glyphs
        var pages: [RenderPage] = []
        var pageIndex = 0
        var currentGlyphLocation = totalGlyphRange.location
        let endGlyphLocation = NSMaxRange(totalGlyphRange)
        
        while currentGlyphLocation < endGlyphLocation {
            // Create a container for this page
            let textContainer = NSTextContainer(size: contentSize)
            textContainer.lineFragmentPadding = 0
            textContainer.maximumNumberOfLines = 0
            textContainer.lineBreakMode = .byWordWrapping
            
            layoutManager.addTextContainer(textContainer)
            
            // Force layout for this container
            layoutManager.ensureLayout(for: textContainer)
            
            // Get glyph range that fit
            let pageGlyphRange = layoutManager.glyphRange(for: textContainer)
            
            // If no glyphs fit, break to avoid infinite loop
            if pageGlyphRange.length == 0 {
                break
            }
            
            // Convert to character range for attribute access
            let charRange = layoutManager.characterRange(forGlyphRange: pageGlyphRange, actualGlyphRange: nil)
            
            // Get paragraph IDs with bounds checking
            var startId: UUID? = nil
            var endId: UUID? = nil
            
            let storageLength = textStorage.length
            if charRange.location < storageLength {
                startId = textStorage.attribute(.paragraphId, at: charRange.location, effectiveRange: nil) as? UUID
            }
            
            let endCharIndex = min(max(charRange.upperBound - 1, charRange.location), storageLength - 1)
            if endCharIndex >= 0 && endCharIndex < storageLength {
                endId = textStorage.attribute(.paragraphId, at: endCharIndex, effectiveRange: nil) as? UUID
            }
            
            let startIdx = startId.flatMap { paragraphIndexMap[$0] } ?? 0
            let endIdx = endId.flatMap { paragraphIndexMap[$0] } ?? 0
            
            pages.append(RenderPage(
                id: pageIndex,
                range: pageGlyphRange,
                textStorage: textStorage,
                textContainer: textContainer,
                contentInsets: contentInsets,
                startParagraphIndex: startIdx,
                endParagraphIndex: endIdx
            ))
            
            currentGlyphLocation = NSMaxRange(pageGlyphRange)
            pageIndex += 1
        }
        
        return LayoutResult(textStorage: textStorage, pages: pages)
    }
    
    // MARK: - Layout V2 (For UnifiedReaderTextView)
    
    func layoutBookV2(
        content: BookContent,
        settings: ReaderSettings,
        theme: ReaderTheme,
        translations: [UUID: String] = [:] // Translations keyed by paragraph ID
    ) -> LayoutResultV2 {
        let result = NSMutableAttributedString()
        var indexMap: [UUID: Int] = [:]
        var paragraphRanges: [NSRange] = []
        
        for (index, paragraph) in content.paragraphs.enumerated() {
            indexMap[paragraph.id] = index
            
            // Record start location
            let startLocation = result.length
            
            // Use translation if available, otherwise original text
            let displayText = translations[paragraph.id] ?? paragraph.content
            
            // Create styled string
            var paraString: NSMutableAttributedString
            
            switch paragraph.type {
            case .header:
                paraString = makeHeaderAttrString(displayText, settings: settings, theme: theme)
            case .subtitle:
                paraString = makeSubtitleAttrString(displayText, settings: settings, theme: theme)
            case .text:
                paraString = makeBodyAttrString(displayText, settings: settings, theme: theme)
            }
            
            // Add paragraph ID attribute
            paraString.addAttribute(.paragraphId, value: paragraph.id, range: NSRange(location: 0, length: paraString.length))
            
            result.append(paraString)
            
            // Record range (including the paragraph text but not the separator)
            paragraphRanges.append(NSRange(location: startLocation, length: paraString.length))
            
            // Add separator
            let separator = NSAttributedString(string: "\n", attributes: paraString.attributes(at: 0, effectiveRange: nil))
            result.append(separator)
        }
        
        let textStorage = NSTextStorage(attributedString: result)
        
        return LayoutResultV2(
            textStorage: textStorage,
            paragraphRanges: paragraphRanges,
            paragraphIndexMap: indexMap
        )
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
