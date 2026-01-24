import UIKit
import SwiftUI
import os

enum ParagraphUpdateAction {
    case translate(String)
    case revert
}

actor TextLayoutEngine {
    struct LayoutResult: Sendable {
        let attributedString: NSAttributedString
        let pages: [RenderPage]
        let paragraphRanges: [NSRange]
        let paragraphIndexMap: [UUID: Int]
    }
    
    struct LayoutResultV2: Sendable {
        let attributedString: NSAttributedString
        let paragraphRanges: [NSRange]
        let paragraphIndexMap: [UUID: Int]
    }
    
    struct LayoutCacheKey: Hashable {
        let bookId: UUID
        let fontSize: Double
        let fontDesign: ReaderFont
        let lineSpacing: Double
        let paragraphSpacing: Double
        let isPagedMode: Bool
        let themeRaw: String
        let pageSize: CGSize
        let paragraphCount: Int
        let translationsHash: Int
        let displayMode: TranslationDisplayMode
        
        init(bookId: UUID, fontSize: Double, fontDesign: ReaderFont, lineSpacing: Double, paragraphSpacing: Double, isPagedMode: Bool, theme: ReaderTheme, pageSize: CGSize, content: BookContent, translations: [UUID: String], displayMode: TranslationDisplayMode) {
            self.bookId = bookId
            self.fontSize = fontSize
            self.fontDesign = fontDesign
            self.lineSpacing = lineSpacing
            self.paragraphSpacing = paragraphSpacing
            self.isPagedMode = isPagedMode
            self.themeRaw = theme.rawValue
            self.pageSize = pageSize
            self.paragraphCount = content.paragraphs.count
            // Compute stable hash for translations
            var hasher = Hasher()
            for (id, text) in translations {
                hasher.combine(id)
                hasher.combine(text)
            }
            self.translationsHash = hasher.finalize()
            self.displayMode = displayMode
        }
    }
    
    private var layoutCache: [LayoutCacheKey: LayoutResult] = [:]
    private let maxCacheSize = 3
    
    func clearCache() {
        layoutCache.removeAll()
    }
    
    func layoutBook(
        content: BookContent,
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double,
        isPagedMode: Bool,
        theme: ReaderTheme,
        pageSize: CGSize,
        safeAreaInsets: UIEdgeInsets = .zero,
        translations: [UUID: String] = [:],
        displayMode: TranslationDisplayMode = .replace
    ) async -> LayoutResult {
        
        let cacheKey = LayoutCacheKey(
            bookId: content.id,
            fontSize: fontSize,
            fontDesign: fontDesign,
            lineSpacing: lineSpacing,
            paragraphSpacing: paragraphSpacing,
            isPagedMode: isPagedMode,
            theme: theme,
            pageSize: pageSize,
            content: content,
            translations: translations,
            displayMode: displayMode
        )
        
        if let cached = layoutCache[cacheKey] {
            Log.layout.debug("Using cached layout (\(cached.pages.count) pages)")
            return cached
        }
        
        Log.layout.debug("Computing layout for \(content.paragraphs.count) paragraphs...")
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // Yield to allow other tasks to proceed before heavy work
        await Task.yield()
        
        let (fullText, paragraphIndexMap, paragraphRanges) = constructAttributedText(
            from: content,
            fontSize: fontSize,
            fontDesign: fontDesign,
            lineSpacing: lineSpacing,
            paragraphSpacing: paragraphSpacing,
            theme: theme,
            translations: translations,
            displayMode: displayMode
        )
        
        // Use local storage for calculation
        let textStorage = NSTextStorage(attributedString: fullText)
        
        let layoutManager = NSLayoutManager()
        layoutManager.allowsNonContiguousLayout = false
        textStorage.addLayoutManager(layoutManager)
        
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
        
        // 1. Measure total layout to ensure glyph generation
        let measureContainer = NSTextContainer(size: CGSize(width: contentWidth, height: .greatestFiniteMagnitude))
        measureContainer.lineFragmentPadding = 0
        measureContainer.lineBreakMode = .byWordWrapping
        layoutManager.addTextContainer(measureContainer)
        
        // Ensure layout
        layoutManager.ensureLayout(for: measureContainer)
        let totalGlyphRange = layoutManager.glyphRange(for: measureContainer)
        
        layoutManager.removeTextContainer(at: 0)
        
        // 2. Paginate using the laid out glyphs
        var pages: [RenderPage] = []
        var pageIndex = 0
        var currentGlyphLocation = totalGlyphRange.location
        let endGlyphLocation = NSMaxRange(totalGlyphRange)
        
        // Create a dedicated text container for pagination loop
        
        while currentGlyphLocation < endGlyphLocation {
            let textContainer = NSTextContainer(size: contentSize)
            textContainer.lineFragmentPadding = 0
            textContainer.maximumNumberOfLines = 0
            textContainer.lineBreakMode = .byWordWrapping
            
            layoutManager.addTextContainer(textContainer)
            layoutManager.ensureLayout(for: textContainer)
            
            let pageGlyphRange = layoutManager.glyphRange(for: textContainer)
            
            if pageGlyphRange.length == 0 {
                break
            }
            
            let charRange = layoutManager.characterRange(forGlyphRange: pageGlyphRange, actualGlyphRange: nil)
            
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
                contentInsets: contentInsets,
                startParagraphIndex: startIdx,
                endParagraphIndex: endIdx
            ))
            
            currentGlyphLocation = NSMaxRange(pageGlyphRange)
            pageIndex += 1
        }
        
        // Cleanup: Remove layout manager to verify no retention cycles and clean up memory
        textStorage.removeLayoutManager(layoutManager)
        
        let result = LayoutResult(
            attributedString: fullText, // Return immutable string
            pages: pages,
            paragraphRanges: paragraphRanges,
            paragraphIndexMap: paragraphIndexMap
        )
        
        layoutCache[cacheKey] = result
        
        if layoutCache.count > maxCacheSize {
            layoutCache.removeValue(forKey: layoutCache.keys.first!)
        }
        
        let elapsed = CFAbsoluteTimeGetCurrent() - startTime
        Log.layout.info("Layout complete - \(pages.count) pages in \(String(format: "%.2f", elapsed))s")
        
        return result
    }
    
    /// Recalculates page boundaries from existing TextStorage without rebuilding attributed text.
    /// Much faster than full layoutBook - used for incremental translation updates.
    func recalculatePages(

        attributedString: NSAttributedString,
        paragraphRanges: [NSRange],
        paragraphIndexMap: [UUID: Int],
        pageSize: CGSize,
        safeAreaInsets: UIEdgeInsets = .zero
    ) -> [RenderPage] {
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // Create local storage for calculation
        let textStorage = NSTextStorage(attributedString: attributedString)
        
        let layoutManager = NSLayoutManager()
        layoutManager.allowsNonContiguousLayout = false
        textStorage.addLayoutManager(layoutManager)
        
        defer {
            // No need to remove layoutManager explicitly in defer if textStorage is local and released,
            // but effectively good practice if we were reusing it.
            // But since textStorage is local scope, it will be deinit'd along with manager.
        }
        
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
        
        // Measure total layout
        let measureContainer = NSTextContainer(size: CGSize(width: contentWidth, height: .greatestFiniteMagnitude))
        measureContainer.lineFragmentPadding = 0
        measureContainer.lineBreakMode = .byWordWrapping
        layoutManager.addTextContainer(measureContainer)
        
        layoutManager.ensureLayout(for: measureContainer)
        let totalGlyphRange = layoutManager.glyphRange(for: measureContainer)
        
        layoutManager.removeTextContainer(at: 0)
        
        // Paginate
        var pages: [RenderPage] = []
        var pageIndex = 0
        var currentGlyphLocation = totalGlyphRange.location
        let endGlyphLocation = NSMaxRange(totalGlyphRange)
        
        while currentGlyphLocation < endGlyphLocation {
            let textContainer = NSTextContainer(size: contentSize)
            textContainer.lineFragmentPadding = 0
            textContainer.maximumNumberOfLines = 0
            textContainer.lineBreakMode = .byWordWrapping
            
            layoutManager.addTextContainer(textContainer)
            layoutManager.ensureLayout(for: textContainer)
            
            let pageGlyphRange = layoutManager.glyphRange(for: textContainer)
            
            if pageGlyphRange.length == 0 {
                break
            }
            
            let charRange = layoutManager.characterRange(forGlyphRange: pageGlyphRange, actualGlyphRange: nil)
            
            // Find paragraph indices for this page
            var startIdx = 0
            var endIdx = 0
            
            let storageLength = textStorage.length
            if charRange.location < storageLength {
                if let id = textStorage.attribute(.paragraphId, at: charRange.location, effectiveRange: nil) as? UUID {
                    startIdx = paragraphIndexMap[id] ?? 0
                }
            }
            
            let endCharIndex = min(max(charRange.upperBound - 1, charRange.location), storageLength - 1)
            if endCharIndex >= 0 && endCharIndex < storageLength {
                if let id = textStorage.attribute(.paragraphId, at: endCharIndex, effectiveRange: nil) as? UUID {
                    endIdx = paragraphIndexMap[id] ?? 0
                }
            }
            
            pages.append(RenderPage(
                id: pageIndex,
                range: charRange,
                contentInsets: contentInsets,
                startParagraphIndex: startIdx,
                endParagraphIndex: endIdx
            ))
            
            currentGlyphLocation = NSMaxRange(pageGlyphRange)
            pageIndex += 1
        }
        
        let elapsed = CFAbsoluteTimeGetCurrent() - startTime
        Log.layout.info("Page recalculation - \(pages.count) pages in \(String(format: "%.3f", elapsed))s")
        
        return pages
    }
    
    func layoutBookV2(
        content: BookContent,
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double,
        theme: ReaderTheme,
        translations: [UUID: String] = [:],
        displayMode: TranslationDisplayMode = .replace
    ) async -> LayoutResultV2 {
        let result = NSMutableAttributedString()
        var indexMap: [UUID: Int] = [:]
        var paragraphRanges: [NSRange] = []
        
        for (index, paragraph) in content.paragraphs.enumerated() {
            indexMap[paragraph.id] = index
            let startLocation = result.length
            
            let paraString = createStyledParagraph(
                paragraph: paragraph,
                translation: translations[paragraph.id],
                fontSize: fontSize,
                fontDesign: fontDesign,
                lineSpacing: lineSpacing,
                paragraphSpacing: paragraphSpacing,
                theme: theme,
                displayMode: displayMode
            )
            
            result.append(paraString)
            paragraphRanges.append(NSRange(location: startLocation, length: paraString.length))
            
            let attributes = paraString.length > 0 ? paraString.attributes(at: 0, effectiveRange: nil) : [:]
            let separator = NSAttributedString(string: "\n", attributes: attributes)
            result.append(separator)
        }
        
        return LayoutResultV2(
            attributedString: result,
            paragraphRanges: paragraphRanges,
            paragraphIndexMap: indexMap
        )
    }
    
    /// Updates specific paragraphs without rebuilding the entire storage.
    @MainActor
    func updateParagraphs(
        in textStorage: NSTextStorage,
        updates: [(index: Int, paragraph: Paragraph, action: ParagraphUpdateAction)],
        currentRanges: [NSRange],
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double,
        theme: ReaderTheme,
        displayMode: TranslationDisplayMode = .replace
    ) -> [NSRange] {
        var mutableRanges = currentRanges
        
        // Use descending order to avoid shifting issues when processing multiple updates
        let sortedUpdates = updates.sorted { $0.index > $1.index }
        
        textStorage.beginEditing()
        
        for update in sortedUpdates {
            let index = update.index
            guard index < mutableRanges.count else { continue }
            
            let currentRange = mutableRanges[index]
            
            if NSMaxRange(currentRange) > textStorage.length {
                Log.layout.error("Range out of bounds for paragraph \(index)")
                continue
            }
            
            let translationText: String?
            if case .translate(let text) = update.action {
                translationText = text
            } else {
                translationText = nil
            }
            
            let newAttrString = createStyledParagraph(
                paragraph: update.paragraph,
                translation: translationText,
                fontSize: fontSize,
                fontDesign: fontDesign,
                lineSpacing: lineSpacing,
                paragraphSpacing: paragraphSpacing,
                theme: theme,
                displayMode: displayMode
            )
            
            let originalLength = currentRange.length
            let newLength = newAttrString.length
            let delta = newLength - originalLength
            
            textStorage.replaceCharacters(in: currentRange, with: newAttrString)
            mutableRanges[index] = NSRange(location: currentRange.location, length: newLength)
            
            if delta != 0 {
                for i in (index + 1)..<mutableRanges.count {
                    mutableRanges[i].location += delta
                }
            }
        }
        
        textStorage.endEditing()
        return mutableRanges
    }
    
    private func constructAttributedText(
        from content: BookContent,
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double,
        theme: ReaderTheme,
        translations: [UUID: String],
        displayMode: TranslationDisplayMode = .replace
    ) -> (NSAttributedString, [UUID: Int], [NSRange]) {
        let result = NSMutableAttributedString()
        var indexMap: [UUID: Int] = [:]
        var paragraphRanges: [NSRange] = []
        
        for (index, paragraph) in content.paragraphs.enumerated() {
            indexMap[paragraph.id] = index
            let startLocation = result.length
            
            let paraString = createStyledParagraph(
                paragraph: paragraph,
                translation: translations[paragraph.id],
                fontSize: fontSize,
                fontDesign: fontDesign,
                lineSpacing: lineSpacing,
                paragraphSpacing: paragraphSpacing,
                theme: theme,
                displayMode: displayMode
            )
            
            result.append(paraString)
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
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double,
        theme: ReaderTheme,
        displayMode: TranslationDisplayMode = .replace
    ) -> NSMutableAttributedString {
        let hasTranslation = translation != nil
        
        // Determine what to display based on mode
        switch displayMode {
        case .off:
            return createSingleParagraph(
                text: paragraph.content,
                type: paragraph.type,
                paragraphId: paragraph.id,
                isTranslated: false,
                fontSize: fontSize,
                fontDesign: fontDesign,
                lineSpacing: lineSpacing,
                paragraphSpacing: paragraphSpacing,
                theme: theme
            )
            
        case .replace:
            let displayText = translation ?? paragraph.content
            return createSingleParagraph(
                text: displayText,
                type: paragraph.type,
                paragraphId: paragraph.id,
                isTranslated: hasTranslation,
                fontSize: fontSize,
                fontDesign: fontDesign,
                lineSpacing: lineSpacing,
                paragraphSpacing: paragraphSpacing,
                theme: theme
            )
            
        case .parallel:
            // Show both: original (smaller, grey) + translation (normal)
            if let translatedText = translation {
                return createParallelParagraph(
                    original: paragraph.content,
                    translation: translatedText,
                    type: paragraph.type,
                    paragraphId: paragraph.id,
                    fontSize: fontSize,
                    fontDesign: fontDesign,
                    lineSpacing: lineSpacing,
                    paragraphSpacing: paragraphSpacing,
                    theme: theme
                )
            } else {
                return createSingleParagraph(
                    text: paragraph.content,
                    type: paragraph.type,
                    paragraphId: paragraph.id,
                    isTranslated: false,
                    fontSize: fontSize,
                    fontDesign: fontDesign,
                    lineSpacing: lineSpacing,
                    paragraphSpacing: paragraphSpacing,
                    theme: theme
                )
            }
        }
    }
    
    /// Creates a single styled paragraph (for off/replace modes)
    private nonisolated func createSingleParagraph(
        text: String,
        type: ParagraphType,
        paragraphId: UUID,
        isTranslated: Bool,
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double,
        theme: ReaderTheme
    ) -> NSMutableAttributedString {
        var paraString: NSMutableAttributedString
        
        switch type {
        case .header:
            paraString = makeHeaderAttrString(text, fontSize: fontSize, fontDesign: fontDesign, paragraphSpacing: paragraphSpacing, theme: theme, isTranslated: isTranslated)
        case .subtitle:
            paraString = makeSubtitleAttrString(text, fontSize: fontSize, fontDesign: fontDesign, paragraphSpacing: paragraphSpacing, theme: theme, isTranslated: isTranslated)
        case .text:
            paraString = makeBodyAttrString(text, fontSize: fontSize, fontDesign: fontDesign, lineSpacing: lineSpacing, paragraphSpacing: paragraphSpacing, theme: theme, isTranslated: isTranslated)
        }
        
        let fullRange = NSRange(location: 0, length: paraString.length)
        paraString.addAttribute(.paragraphId, value: paragraphId, range: fullRange)
        
        if isTranslated {
            paraString.addAttribute(.isTranslated, value: true, range: fullRange)
        }
        
        return paraString
    }
    
    /// Creates a parallel paragraph with original (small, grey) + translation (normal)
    private nonisolated func createParallelParagraph(
        original: String,
        translation: String,
        type: ParagraphType,
        paragraphId: UUID,
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double,
        theme: ReaderTheme
    ) -> NSMutableAttributedString {
        let result = NSMutableAttributedString()
        
        // Original text styling - smaller and grey
        let originalFontSize = fontSize * 0.75
        let originalFont = fontDesign.uiFont(size: originalFontSize, bold: type == .header || type == .subtitle)
        let originalColor = theme.uiTextColor.withAlphaComponent(0.5)
        
        let originalStyle = NSMutableParagraphStyle()
        originalStyle.alignment = type == .header || type == .subtitle ? .center : .justified
        originalStyle.paragraphSpacing = 4
        originalStyle.lineSpacing = lineSpacing * 0.8
        if type == .text {
            originalStyle.firstLineHeadIndent = originalFontSize * 1.5
        }
        
        let originalAttrs: [NSAttributedString.Key: Any] = [
            .font: originalFont,
            .foregroundColor: originalColor,
            .paragraphStyle: originalStyle
        ]
        
        let originalStr = NSAttributedString(string: original + "\n", attributes: originalAttrs)
        result.append(originalStr)
        
        // Translation text styling - normal with slight tint
        let translationFont = fontDesign.uiFont(size: fontSize, bold: type == .header || type == .subtitle)
        let translationColor = blendColors(theme.uiTextColor, with: theme.uiTintColor, ratio: 0.15)
        
        let translationStyle = NSMutableParagraphStyle()
        translationStyle.alignment = type == .header || type == .subtitle ? .center : .justified
        translationStyle.paragraphSpacing = paragraphSpacing
        translationStyle.lineSpacing = lineSpacing
        if type == .text {
            translationStyle.firstLineHeadIndent = fontSize * 1.5
        }
        translationStyle.hyphenationFactor = 1.0
        
        let translationAttrs: [NSAttributedString.Key: Any] = [
            .font: translationFont,
            .foregroundColor: translationColor,
            .paragraphStyle: translationStyle
        ]
        
        let translationStr = NSAttributedString(string: translation, attributes: translationAttrs)
        result.append(translationStr)
        
        // Add paragraph ID and translated marker to entire range
        let fullRange = NSRange(location: 0, length: result.length)
        result.addAttribute(.paragraphId, value: paragraphId, range: fullRange)
        result.addAttribute(.isTranslated, value: true, range: fullRange)
        
        return result
    }
    
    
    private nonisolated func makeHeaderAttrString(_ text: String, fontSize: Double, fontDesign: ReaderFont, paragraphSpacing: Double, theme: ReaderTheme, isTranslated: Bool = false) -> NSMutableAttributedString {
        let font = fontDesign.uiFont(size: fontSize * 1.5, bold: true)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        paragraphStyle.paragraphSpacing = paragraphSpacing
        paragraphStyle.lineHeightMultiple = 1.2
        
        let textColor = isTranslated 
            ? theme.uiTintColor.withAlphaComponent(0.9)
            : theme.uiTextColor
        
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle
        ]
        
        return NSMutableAttributedString(string: text, attributes: attrs)
    }
    
    private nonisolated func makeSubtitleAttrString(_ text: String, fontSize: Double, fontDesign: ReaderFont, paragraphSpacing: Double, theme: ReaderTheme, isTranslated: Bool = false) -> NSMutableAttributedString {
        let font = fontDesign.uiFont(size: fontSize * 1.2, bold: true)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        paragraphStyle.paragraphSpacing = paragraphSpacing
        paragraphStyle.lineHeightMultiple = 1.1
        
        let textColor = isTranslated 
            ? theme.uiTintColor.withAlphaComponent(0.8)
            : theme.uiTextColor.withAlphaComponent(0.8)
        
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle
        ]
        
        return NSMutableAttributedString(string: text, attributes: attrs)
    }
    
    private nonisolated func makeBodyAttrString(_ text: String, fontSize: Double, fontDesign: ReaderFont, lineSpacing: Double, paragraphSpacing: Double, theme: ReaderTheme, isTranslated: Bool = false) -> NSMutableAttributedString {
        let font = fontDesign.uiFont(size: fontSize, bold: false)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .justified
        paragraphStyle.firstLineHeadIndent = fontSize * 1.5 
        paragraphStyle.paragraphSpacing = paragraphSpacing
        paragraphStyle.lineHeightMultiple = 1.0
        paragraphStyle.lineSpacing = lineSpacing
        paragraphStyle.hyphenationFactor = 1.0 
        
        let textColor: UIColor
        if isTranslated {
            let tint = theme.uiTintColor
            let original = theme.uiTextColor
            textColor = blendColors(original, with: tint, ratio: 0.15)
        } else {
            textColor = theme.uiTextColor
        }
        
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle
        ]
        
        return NSMutableAttributedString(string: text, attributes: attrs)
    }
    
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
