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
    nonisolated(unsafe) static let isTranslated = NSAttributedString.Key("AiReader.IsTranslated")
}

// MARK: - Update Action
enum ParagraphUpdateAction {
    case translate(String)
    case revert
}

actor TextLayoutEngine {
    
    // MARK: - Layout Result (For PageViewController)
    struct LayoutResult {
        let textStorage: NSTextStorage
        let pages: [RenderPage]
        let paragraphRanges: [NSRange]
        let paragraphIndexMap: [UUID: Int]
    }
    
    // MARK: - Layout Result V2 (For UnifiedReaderTextView)
    struct LayoutResultV2 {
        let textStorage: NSTextStorage
        let paragraphRanges: [NSRange] // Character range for each paragraph
        let paragraphIndexMap: [UUID: Int] // Maps paragraph ID to index
    }
    
    // MARK: - Caching
    
    /// Cache key for layout results
    struct LayoutCacheKey: Hashable {
        let settingsHash: Int
        let themeRaw: String
        let pageSize: CGSize
        let paragraphCount: Int
        let translationsCount: Int
        
        init(settings: ReaderSettings, theme: ReaderTheme, pageSize: CGSize, content: BookContent, translations: [UUID: String]) {
            var hasher = Hasher()
            hasher.combine(settings.fontSize)
            hasher.combine(settings.fontDesign)
            hasher.combine(settings.lineSpacing)
            hasher.combine(settings.paragraphSpacing)
            hasher.combine(settings.isPagedMode)
            self.settingsHash = hasher.finalize()
            
            self.themeRaw = theme.rawValue
            self.pageSize = pageSize
            self.paragraphCount = content.paragraphs.count
            self.translationsCount = translations.count
        }
    }
    
    /// Cached layout results (limited to 3 entries)
    private var layoutCache: [LayoutCacheKey: LayoutResult] = [:]
    private var layoutCacheV2: [Int: LayoutResultV2] = [:] // Key: settings+theme hash
    private let maxCacheSize = 3
    
    /// Clears the layout cache (call when book changes)
    func clearCache() {
        layoutCache.removeAll()
        layoutCacheV2.removeAll()
    }
    
    // MARK: - Layout Logic
    
    func layoutBook(
        content: BookContent,
        settings: ReaderSettings,
        theme: ReaderTheme,
        pageSize: CGSize,
        safeAreaInsets: UIEdgeInsets = .zero,
        translations: [UUID: String] = [:]
    ) -> LayoutResult {
        
        // OPTIMIZATION: Check cache first
        let cacheKey = LayoutCacheKey(
            settings: settings,
            theme: theme,
            pageSize: pageSize,
            content: content,
            translations: translations
        )
        
        if let cached = layoutCache[cacheKey] {
            print("📦 TextLayoutEngine: Using cached layout (\(cached.pages.count) pages)")
            return cached
        }
        
        print("⚙️ TextLayoutEngine: Computing layout for \(content.paragraphs.count) paragraphs...")
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // 1. Construct the complete attributed string
        let (fullText, paragraphIndexMap, paragraphRanges) = constructAttributedText(from: content, settings: settings, theme: theme, translations: translations)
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
                range: charRange,
                textStorage: textStorage,
                contentInsets: contentInsets,
                startParagraphIndex: startIdx,
                endParagraphIndex: endIdx
            ))
            
            currentGlyphLocation = NSMaxRange(pageGlyphRange)
            pageIndex += 1
        }
        
        let result = LayoutResult(
            textStorage: textStorage, 
            pages: pages,
            paragraphRanges: paragraphRanges,
            paragraphIndexMap: paragraphIndexMap
        )
        
        // Store in cache
        layoutCache[cacheKey] = result
        
        // Prune cache if too large
        if layoutCache.count > maxCacheSize {
            layoutCache.removeValue(forKey: layoutCache.keys.first!)
        }
        
        let elapsed = CFAbsoluteTimeGetCurrent() - startTime
        print("✅ TextLayoutEngine: Layout complete - \(pages.count) pages in \(String(format: "%.2f", elapsed))s")
        
        return result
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
            
            // Create styled string using helper
            let paraString = createStyledParagraph(
                paragraph: paragraph,
                translation: translations[paragraph.id],
                settings: settings,
                theme: theme
            )
            
            result.append(paraString)
            
            // Record range (including the paragraph text but not the separator)
            paragraphRanges.append(NSRange(location: startLocation, length: paraString.length))
            
            // Add separator
            // Use explicit nil cast to resolve "nil requires contextual type" if needed, 
            // or just use attributes from start of string.
            let attributes = paraString.length > 0 ? paraString.attributes(at: 0, effectiveRange: nil) : [:]
            let separator = NSAttributedString(string: "\n", attributes: attributes)
            result.append(separator)
        }
        
        let textStorage = NSTextStorage(attributedString: result)
        
        return LayoutResultV2(
            textStorage: textStorage,
            paragraphRanges: paragraphRanges,
            paragraphIndexMap: indexMap
        )
    }
    
    // MARK: - Incremental Updates (V2)
    
    /// Updates specific paragraphs in the existing text storage without a full rebuild.
    /// Returns the updated paragraph ranges.
    @MainActor
    func updateParagraphs(
        in textStorage: NSTextStorage,
        updates: [(index: Int, paragraph: Paragraph, action: ParagraphUpdateAction)],
        currentRanges: [NSRange],
        settings: ReaderSettings,
        theme: ReaderTheme
    ) -> [NSRange] {
        var mutableRanges = currentRanges
        
        // Sort updates by index descending to handle multiple updates correctly.
        // Replacing text at P100 changes indexes for P101+, but not for P0-P99.
        // By processing descending, we avoid complicating index calculations for earlier paragraphs.
        let sortedUpdates = updates.sorted { $0.index > $1.index }
        
        // Batch updates to textStorage?
        textStorage.beginEditing()
        
        for update in sortedUpdates {
            let index = update.index
            guard index < mutableRanges.count else { continue }
            
            let currentRange = mutableRanges[index]
            
            // Safety check: ensure range is valid in storage
            if NSMaxRange(currentRange) > textStorage.length {
                print("TextLayoutEngine: Range out of bounds for paragraph \(index)")
                continue
            }
            
            // Determine text to display
            let translationText: String?
            if case .translate(let text) = update.action {
                translationText = text
            } else {
                translationText = nil
            }
            
            // Create new string
            let newAttrString = createStyledParagraph(
                paragraph: update.paragraph,
                translation: translationText,
                settings: settings,
                theme: theme
            )
            
            // Calculate delta
            let originalLength = currentRange.length
            let newLength = newAttrString.length
            let delta = newLength - originalLength
            
            // Replace in storage
            textStorage.replaceCharacters(in: currentRange, with: newAttrString)
            
            // Update range for this paragraph
            mutableRanges[index] = NSRange(location: currentRange.location, length: newLength)
            
            // Shift all subsequent ranges
            // This is the O(N) part inside the loop.
            // With Swift arrays, this is fast enough for typical book sizes (thousands).
            if delta != 0 {
                for i in (index + 1)..<mutableRanges.count {
                    mutableRanges[i].location += delta
                }
            }
        }
        
        textStorage.endEditing()
        
        return mutableRanges
    }
    
    // MARK: - Helper Construction
    
    /// Builds the full attributed text for the book.
    /// Returns: (attributedText, paragraphIndexMap, paragraphRanges)
    private func constructAttributedText(from content: BookContent, settings: ReaderSettings, theme: ReaderTheme, translations: [UUID: String]) -> (NSAttributedString, [UUID: Int], [NSRange]) {
        let result = NSMutableAttributedString()
        var indexMap: [UUID: Int] = [:]
        var paragraphRanges: [NSRange] = []
        
        for (index, paragraph) in content.paragraphs.enumerated() {
            indexMap[paragraph.id] = index
            
            let startLocation = result.length
            
            let paraString = createStyledParagraph(
                paragraph: paragraph,
                translation: translations[paragraph.id],
                settings: settings,
                theme: theme
            )
            
            result.append(paraString)
            
            // Record paragraph range (without separator)
            paragraphRanges.append(NSRange(location: startLocation, length: paraString.length))
            
            let attributes = paraString.length > 0 ? paraString.attributes(at: 0, effectiveRange: nil) : [:]
            let separator = NSAttributedString(string: "\n", attributes: attributes)
            result.append(separator)
        }
        
        return (result, indexMap, paragraphRanges)
    }
    
    nonisolated func createStyledParagraph(
        paragraph: Paragraph,
        translation: String?,
        settings: ReaderSettings,
        theme: ReaderTheme
    ) -> NSMutableAttributedString {
        let isTranslated = translation != nil
        let displayText = translation ?? paragraph.content
        var paraString: NSMutableAttributedString
        
        switch paragraph.type {
        case .header:
            paraString = makeHeaderAttrString(displayText, settings: settings, theme: theme, isTranslated: isTranslated)
        case .subtitle:
            paraString = makeSubtitleAttrString(displayText, settings: settings, theme: theme, isTranslated: isTranslated)
        case .text:
            paraString = makeBodyAttrString(displayText, settings: settings, theme: theme, isTranslated: isTranslated)
        }
        
        // Add paragraph ID attribute
        let fullRange = NSRange(location: 0, length: paraString.length)
        paraString.addAttribute(.paragraphId, value: paragraph.id, range: fullRange)
        
        // Mark as translated for animation
        if isTranslated {
            paraString.addAttribute(.isTranslated, value: true, range: fullRange)
        }
        
        return paraString
    }
    
    // MARK: - Font Cache (Optimized)
    
    /// Thread-safe font cache with automatic memory management
    private final class FontCache: @unchecked Sendable {
        private let cache = NSCache<NSString, UIFont>()
        
        init() {
            cache.countLimit = 50 // Limit to 50 fonts in cache
        }
        
        func get(_ key: String) -> UIFont? {
            cache.object(forKey: key as NSString)
        }
        
        func set(_ key: String, font: UIFont) {
            cache.setObject(font, forKey: key as NSString)
        }
    }
    
    private static let fontCache = FontCache()
    
    private nonisolated func getFont(settings: ReaderSettings, size: CGFloat, bold: Bool = false) -> UIFont {
        // Generate cache key from font parameters
        let designName: String
        switch settings.fontDesign.design {
        case .serif: designName = "serif"
        case .rounded: designName = "rounded"
        case .monospaced: designName = "mono"
        default: designName = "default"
        }
        let cacheKey = "\(Int(size * 10))-\(designName)-\(bold)" // Use Int for consistent key
        
        // Check cache first
        if let cachedFont = Self.fontCache.get(cacheKey) {
            return cachedFont
        }
        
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
        
        let font = UIFont(descriptor: descriptor, size: size)
        
        // Store in cache
        Self.fontCache.set(cacheKey, font: font)
        
        return font
    }
    
    private nonisolated func makeHeaderAttrString(_ text: String, settings: ReaderSettings, theme: ReaderTheme, isTranslated: Bool = false) -> NSMutableAttributedString {
        let font = getFont(settings: settings, size: settings.fontSize * 1.5, bold: true)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        paragraphStyle.paragraphSpacing = settings.paragraphSpacing
        paragraphStyle.lineHeightMultiple = 1.2
        
        // Subtle tint for translated text
        let textColor = isTranslated 
            ? UIColor(theme.tintColor).withAlphaComponent(0.9)
            : UIColor(theme.textColor)
        
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle
        ]
        
        return NSMutableAttributedString(string: text, attributes: attrs)
    }
    
    private nonisolated func makeSubtitleAttrString(_ text: String, settings: ReaderSettings, theme: ReaderTheme, isTranslated: Bool = false) -> NSMutableAttributedString {
        let font = getFont(settings: settings, size: settings.fontSize * 1.2, bold: true)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        paragraphStyle.paragraphSpacing = settings.paragraphSpacing
        paragraphStyle.lineHeightMultiple = 1.1
        
        // Subtle tint for translated text
        let textColor = isTranslated 
            ? UIColor(theme.tintColor).withAlphaComponent(0.8)
            : UIColor(theme.textColor).withAlphaComponent(0.8)
        
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle
        ]
        
        return NSMutableAttributedString(string: text, attributes: attrs)
    }
    
    private nonisolated func makeBodyAttrString(_ text: String, settings: ReaderSettings, theme: ReaderTheme, isTranslated: Bool = false) -> NSMutableAttributedString {
        let font = getFont(settings: settings, size: settings.fontSize, bold: false)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .justified
        paragraphStyle.firstLineHeadIndent = settings.fontSize * 1.5 // Indentation
        paragraphStyle.paragraphSpacing = settings.paragraphSpacing
        paragraphStyle.lineHeightMultiple = 1.0
        paragraphStyle.lineSpacing = settings.lineSpacing
        paragraphStyle.hyphenationFactor = 1.0 // Enable hyphenation
        
        // Subtle tint for translated text — slightly different shade to indicate it's a translation
        let textColor: UIColor
        if isTranslated {
            // Mix the text color with a hint of tint for visual feedback
            let tint = UIColor(theme.tintColor)
            let original = UIColor(theme.textColor)
            textColor = blendColors(original, with: tint, ratio: 0.15)
        } else {
            textColor = UIColor(theme.textColor)
        }
        
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle
        ]
        
        return NSMutableAttributedString(string: text, attributes: attrs)
    }
    
    /// Blends two colors together with a given ratio (0.0 = color1, 1.0 = color2)
    private nonisolated func blendColors(_ color1: UIColor, with color2: UIColor, ratio: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        
        color1.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        color2.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        
        return UIColor(
            red: r1 + (r2 - r1) * ratio,
            green: g1 + (g2 - g1) * ratio,
            blue: b1 + (b2 - b1) * ratio,
            alpha: a1
        )
    }
}
