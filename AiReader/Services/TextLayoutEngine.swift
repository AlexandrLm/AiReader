import UIKit
import SwiftUI
import os
import NaturalLanguage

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
    
    struct LayoutStyles {
        let bodyFont: UIFont
        let headerFont: UIFont
        let subtitleFont: UIFont
        let boldBodyFont: UIFont
        let bodyStyle: NSParagraphStyle
        let headerStyle: NSParagraphStyle
        let subtitleStyle: NSParagraphStyle
        
        // Translated variants (different indent/color handling might strictly be in attributes but styles help)
        // Actually, style is mostly same except maybe alignment.
        // We can reuse styles for translated if they are identical.
        // Parallel mode uses different styles (alignment centered vs justified etc).
        
        init(fontSize: Double, fontDesign: ReaderFont, lineSpacing: Double, paragraphSpacing: Double) {
            self.bodyFont = fontDesign.uiFont(size: fontSize, bold: false)
            self.boldBodyFont = fontDesign.uiFont(size: fontSize, bold: true)
            self.headerFont = fontDesign.uiFont(size: fontSize * 1.5, bold: true)
            self.subtitleFont = fontDesign.uiFont(size: fontSize * 1.2, bold: true)
            
            let body = NSMutableParagraphStyle()
            body.alignment = .justified
            body.firstLineHeadIndent = fontSize * 1.5
            body.paragraphSpacing = paragraphSpacing
            body.lineHeightMultiple = 1.0
            body.lineSpacing = lineSpacing
            body.hyphenationFactor = 1.0
            self.bodyStyle = body
            
            let header = NSMutableParagraphStyle()
            header.alignment = .center
            header.paragraphSpacing = paragraphSpacing
            header.lineHeightMultiple = 1.2
            self.headerStyle = header
            
            let subtitle = NSMutableParagraphStyle()
            subtitle.alignment = .center
            subtitle.paragraphSpacing = paragraphSpacing
            subtitle.lineHeightMultiple = 1.1
            self.subtitleStyle = subtitle
        }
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
        let glossaryHash: Int
        let searchQuery: String?
        
        init(bookId: UUID, fontSize: Double, fontDesign: ReaderFont, lineSpacing: Double, paragraphSpacing: Double, isPagedMode: Bool, theme: ReaderTheme, pageSize: CGSize, content: BookContent, translations: [UUID: String], displayMode: TranslationDisplayMode, glossary: [String: String], searchQuery: String?) {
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
            let sortedTranslations = translations.sorted { $0.key.uuidString < $1.key.uuidString }
            for (id, text) in sortedTranslations {
                hasher.combine(id)
                hasher.combine(text)
            }
            self.translationsHash = hasher.finalize()
            
            self.displayMode = displayMode
            
            var glossaryHasher = Hasher()
            for (term, translation) in glossary.sorted(by: { $0.key < $1.key }) {
                glossaryHasher.combine(term)
                glossaryHasher.combine(translation)
            }
            self.glossaryHash = glossaryHasher.finalize()
            self.searchQuery = searchQuery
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
        translations: [UUID: String],
        displayMode: TranslationDisplayMode,
        glossary: [String: String] = [:],
        searchQuery: String? = nil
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
            displayMode: displayMode,
            glossary: glossary,
            searchQuery: searchQuery
        )
        
        if let cached = layoutCache[cacheKey] {
            Log.layout.debug("Using cached layout (\(cached.pages.count) pages)")
            return cached
        }
        
        let lemmaMap = prepareGlossaryLemmas(from: glossary)
        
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
            displayMode: displayMode,
            glossary: glossary,
            lemmaMap: lemmaMap,
            binaries: content.binaries,
            contentWidth: max(pageSize.width - safeAreaInsets.left - safeAreaInsets.right - 40, 100),
            searchQuery: searchQuery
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
        displayMode: TranslationDisplayMode = .replace,
        glossary: [String: String] = [:],
        searchQuery: String? = nil
    ) async -> LayoutResultV2 {
        let lemmaMap = prepareGlossaryLemmas(from: glossary)
        let result = NSMutableAttributedString()
        var indexMap: [UUID: Int] = [:]
        var paragraphRanges: [NSRange] = []
        
        let styles = LayoutStyles(fontSize: fontSize, fontDesign: fontDesign, lineSpacing: lineSpacing, paragraphSpacing: paragraphSpacing)
        
        // Approximate content width. In V2 (Unified), width is dynamic, but we need something for images.
        // Assuming typical screen width if unknown.
        let contentWidth = 350.0 
        
        for (index, paragraph) in content.paragraphs.enumerated() {
            indexMap[paragraph.id] = index
            let startLocation = result.length
            
            let paraString = createStyledParagraph(
                paragraph: paragraph,
                translation: translations[paragraph.id],
                styles: styles,
                theme: theme,
                displayMode: displayMode,
                glossary: glossary,
                lemmaMap: lemmaMap,
                binaries: content.binaries,
                contentWidth: contentWidth,
                searchQuery: searchQuery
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
        displayMode: TranslationDisplayMode = .replace,
        glossary: [String: String] = [:],
        binaries: [String: Data] = [:],
        searchQuery: String? = nil
    ) -> [NSRange] {
        let lemmaMap = prepareGlossaryLemmas(from: glossary)
        var mutableRanges = currentRanges
        
        // Use descending order to avoid shifting issues when processing multiple updates
        let sortedUpdates = updates.sorted { $0.index > $1.index }
        
        let styles = LayoutStyles(fontSize: fontSize, fontDesign: fontDesign, lineSpacing: lineSpacing, paragraphSpacing: paragraphSpacing)
        
        textStorage.beginEditing()
        
        // Approximate content width for updates (assuming we don't resize often during translation updates)
        let contentWidth = 350.0
        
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
                styles: styles,
                theme: theme,
                displayMode: displayMode,
                glossary: glossary,
                lemmaMap: lemmaMap,
                binaries: binaries,
                contentWidth: contentWidth,
                searchQuery: searchQuery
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
        displayMode: TranslationDisplayMode = .replace,
        glossary: [String: String] = [:],
        lemmaMap: [String: String],
        binaries: [String: Data] = [:],
        contentWidth: CGFloat = 300,
        searchQuery: String? = nil
    ) -> (NSAttributedString, [UUID: Int], [NSRange]) {
        let result = NSMutableAttributedString()
        var indexMap: [UUID: Int] = [:]
        var paragraphRanges: [NSRange] = []
        
        let styles = LayoutStyles(fontSize: fontSize, fontDesign: fontDesign, lineSpacing: lineSpacing, paragraphSpacing: paragraphSpacing)
        
        for (index, paragraph) in content.paragraphs.enumerated() {
            indexMap[paragraph.id] = index
            let startLocation = result.length
            
            let paraString = createStyledParagraph(
                paragraph: paragraph,
                translation: translations[paragraph.id],
                styles: styles,
                theme: theme,
                displayMode: displayMode,
                glossary: glossary,
                lemmaMap: lemmaMap,
                binaries: binaries,
                contentWidth: contentWidth,
                searchQuery: searchQuery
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
        styles: LayoutStyles,
        theme: ReaderTheme,
        displayMode: TranslationDisplayMode = .replace,
        glossary: [String: String] = [:],
        lemmaMap: [String: String] = [:],
        binaries: [String: Data] = [:],
        contentWidth: CGFloat = 300,
        searchQuery: String? = nil
    ) -> NSMutableAttributedString {
        let hasTranslation = translation != nil
        
        var resultString: NSMutableAttributedString
        
        // Determine what to display based on mode
        switch displayMode {
        case .off:
            resultString = createSingleParagraph(
                text: paragraph.content,
                type: paragraph.type,
                paragraphId: paragraph.id,
                isTranslated: false,
                styles: styles,
                theme: theme
            )
            
        case .replace:
            let displayText = translation ?? paragraph.content
            resultString = createSingleParagraph(
                text: displayText,
                type: paragraph.type,
                paragraphId: paragraph.id,
                isTranslated: hasTranslation,
                styles: styles,
                theme: theme
            )
            
        case .parallel:
            // Show both: original (smaller, grey) + translation (normal)
            if let translatedText = translation {
                resultString = createParallelParagraph(
                    original: paragraph.content,
                    translation: translatedText,
                    type: paragraph.type,
                    paragraphId: paragraph.id,
                    styles: styles,
                    theme: theme
                )
            } else {
                resultString = createSingleParagraph(
                    text: paragraph.content,
                    type: paragraph.type,
                    paragraphId: paragraph.id,
                    isTranslated: false,
                    styles: styles,
                    theme: theme
                )
            }
        }
        
        // Process inline markers (Notes and Images)
        processInlineContent(in: resultString, binaries: binaries, contentWidth: contentWidth, theme: theme, styles: styles)
        
        // Apply Glossary Highlighting
        applyGlossaryHighlighting(to: resultString, glossary: glossary, lemmaMap: lemmaMap, theme: theme, styles: styles)
        
        // Apply Search Highlighting
        if let query = searchQuery, !query.isEmpty {
            applySearchHighlighting(to: resultString, query: query, theme: theme)
        }
        
        return resultString
    }
    
    // Helper to process {{note:...}} and {{image:...}}
    private nonisolated func processInlineContent(
        in attributedString: NSMutableAttributedString,
        binaries: [String: Data],
        contentWidth: CGFloat,
        theme: ReaderTheme,
        styles: LayoutStyles
    ) {
        let text = attributedString.string as NSString
        
        // 1. Process Images: {{image:ID}}
        // We iterate backwards to avoiding invalidating ranges
        let imagePattern = "\\{\\{image:([^}]+)\\}\\}"
        if let regex = try? NSRegularExpression(pattern: imagePattern) {
            let matches = regex.matches(in: String(text), range: NSRange(location: 0, length: text.length))
            
            for match in matches.reversed() {
                let fullRange = match.range
                if fullRange.location != NSNotFound, let idRange = Range(match.range(at: 1), in: String(text)) {
                    let imageId = String(String(text)[idRange])
                    
                    if let imageData = binaries[imageId], let image = UIImage(data: imageData) {
                        let attachment = NSTextAttachment()
                        attachment.image = image
                        
                        // Resize image to fit content width while maintaining aspect ratio
                        let originalSize = image.size
                        let scaleFactor = min(1.0, (contentWidth - 20) / originalSize.width)
                        let newSize = CGSize(width: originalSize.width * scaleFactor, height: originalSize.height * scaleFactor)
                        attachment.bounds = CGRect(origin: .zero, size: newSize)
                        
                        let attrString = NSAttributedString(attachment: attachment)
                        
                        // Insert newline before and after for block images, or just inline?
                        // User requested "inline", but big images usually block.
                        // Lets wrap in newlines to be safe for layout
                        let replacement = NSMutableAttributedString(string: "\n")
                        replacement.append(attrString)
                        replacement.append(NSAttributedString(string: "\n"))
                        
                        // Copy existing paragraph style from replaced text to maintain alignment
                         attributedString.enumerateAttributes(in: NSRange(location: fullRange.location, length: 1), options: []) { attributes, _, _ in
                             replacement.addAttributes(attributes, range: NSRange(location: 0, length: replacement.length))
                         }
                        
                        attributedString.replaceCharacters(in: fullRange, with: replacement)
                    } else {
                        // Image not found, remove marker
                        attributedString.replaceCharacters(in: fullRange, with: "")
                    }
                }
            }
        }
        
        // 2. Process Notes: {{note:ID|TEXT}}
        let textAfterImages = attributedString.string as NSString // Refresh string after image edits
        let notePattern = "\\{\\{note:([^|]+)\\|([^}]+)\\}\\}"
        
        if let regex = try? NSRegularExpression(pattern: notePattern) {
             let matches = regex.matches(in: String(textAfterImages), range: NSRange(location: 0, length: textAfterImages.length))
             
             for match in matches.reversed() {
                 let fullRange = match.range
                 if fullRange.location != NSNotFound,
                    let idRange = Range(match.range(at: 1), in: String(textAfterImages)),
                    let contentRange = Range(match.range(at: 2), in: String(textAfterImages)) {
                     
                     let noteId = String(String(textAfterImages)[idRange])
                     let noteText = String(String(textAfterImages)[contentRange])
                     
                     let replacement = NSMutableAttributedString(string: noteText)
                     
                     // Apply Footnote Style
                     // 1. Superscript or distinct color?
                     // 2. Add .footnoteId attribute
                     
                     let attributes: [NSAttributedString.Key: Any] = [
                        .footnoteId: noteId,
                        .foregroundColor: theme.uiTintColor,
                        .baselineOffset: 3, // Superscript effect
                        .font: styles.bodyFont.withSize(styles.bodyFont.pointSize * 0.8)
                     ]
                     
                     replacement.addAttributes(attributes, range: NSRange(location: 0, length: replacement.length))
                     
                      // Copy Paragraph Style
                      attributedString.enumerateAttributes(in: NSRange(location: fullRange.location, length: 1), options: []) { originalAttrs, _, _ in
                          if let paraStyle = originalAttrs[.paragraphStyle] {
                              replacement.addAttribute(.paragraphStyle, value: paraStyle, range: NSRange(location: 0, length: replacement.length))
                          }
                      }
                     
                     attributedString.replaceCharacters(in: fullRange, with: replacement)
                 }
             }
        }
    }
    
    private nonisolated func applySearchHighlighting(to attributedString: NSMutableAttributedString, query: String, theme: ReaderTheme) {
        let text = attributedString.string
        // Simple case-insensitive search
        var searchRange = text.startIndex..<text.endIndex
        
        while let matchRange = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], range: searchRange) {
             let nsRange = NSRange(matchRange, in: text)
             
             // Highlighting style: Yellow background
             // For dark mode, maybe a different color? 
             // User requested "Yellow background".
             // We can use a semi-transparent yellow/orange that works on both dark/light
             let highlightColor = UIColor.systemYellow.withAlphaComponent(0.4)
             
             attributedString.addAttribute(.backgroundColor, value: highlightColor, range: nsRange)
             attributedString.addAttribute(.searchHighlight, value: true, range: nsRange)
             
             // Move to next
             if matchRange.upperBound < text.endIndex {
                 searchRange = matchRange.upperBound..<text.endIndex
             } else {
                 break
             }
        }
    }
    
    // Helper to apply highlighting
    private nonisolated func applyGlossaryHighlighting(
        to attributedString: NSMutableAttributedString,
        glossary: [String: String],
        lemmaMap: [String: String],
        theme: ReaderTheme,
        styles: LayoutStyles
    ) {
        guard !glossary.isEmpty else { return }
        
        let text = attributedString.string
        let range = NSRange(location: 0, length: text.utf16.count)
        
        // 1. Lemma-based matching for single words (case-insensitive)
        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = text
        
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lemma, options: [.omitPunctuation, .omitWhitespace]) { tag, tokenRange in
            let word = String(text[tokenRange]).lowercased()
            let lemma = tag?.rawValue.lowercased() ?? word
            
            // Check if either word itself or its lemma is in our map
            if let originalTerm = lemmaMap[lemma] ?? lemmaMap[word] {
                let matchRange = NSRange(tokenRange, in: text)
                applyStyle(to: attributedString, range: matchRange, term: originalTerm, theme: theme, styles: styles)
            }
            return true
        }
        
        // 2. Regex-based fallback for multi-word phrases or terms with specific requirements
        // We only do this for terms that have spaces or weren't matched by lemmas (to be safe)
        for (term, translation) in glossary {
            let isPhrase = term.contains(" ") || translation.contains(" ")
            if !isPhrase { continue }
            
            let patterns = [
                "\\b\(NSRegularExpression.escapedPattern(for: term))\\b",
                "\\b\(NSRegularExpression.escapedPattern(for: translation))\\b"
            ]
            
            for pattern in patterns {
                guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
                regex.enumerateMatches(in: text, options: [], range: range) { result, _, _ in
                    guard let matchRange = result?.range else { return }
                    applyStyle(to: attributedString, range: matchRange, term: term, theme: theme, styles: styles)
                }
            }
        }
    }
    
    private nonisolated func applyStyle(to attributedString: NSMutableAttributedString, range: NSRange, term: String, theme: ReaderTheme, styles: LayoutStyles) {
        // Only apply if not already highlighted as glossary (avoid double highlights)
        if attributedString.attribute(.glossaryTerm, at: range.location, effectiveRange: nil) != nil {
            return
        }

        let currentFont = attributedString.attribute(.font, at: range.location, effectiveRange: nil) as? UIFont
        
        if let font = currentFont {
            if let boldDescriptor = font.fontDescriptor.withSymbolicTraits(.traitBold) {
                let boldFont = UIFont(descriptor: boldDescriptor, size: font.pointSize)
                attributedString.addAttribute(.font, value: boldFont, range: range)
            } else {
                attributedString.addAttribute(.font, value: styles.boldBodyFont.withSize(font.pointSize), range: range)
            }
        }
        
        attributedString.addAttribute(.glossaryTerm, value: term, range: range)
        
        let highlightColor = theme.uiTintColor.withAlphaComponent(0.25)
        attributedString.addAttribute(.backgroundColor, value: highlightColor, range: range)
        
        attributedString.addAttribute(.underlineStyle, value: NSUnderlineStyle.thick.rawValue, range: range)
        attributedString.addAttribute(.underlineColor, value: theme.uiTintColor.withAlphaComponent(0.6), range: range)
    }
    
    /// Creates a single styled paragraph (for off/replace modes)
    private nonisolated func createSingleParagraph(
        text: String,
        type: ParagraphType,
        paragraphId: UUID,
        isTranslated: Bool,
        styles: LayoutStyles,
        theme: ReaderTheme
    ) -> NSMutableAttributedString {
        var paraString: NSMutableAttributedString
        
        switch type {
        case .header:
            paraString = makeHeaderAttrString(text, styles: styles, theme: theme, isTranslated: isTranslated)
        case .subtitle:
            paraString = makeSubtitleAttrString(text, styles: styles, theme: theme, isTranslated: isTranslated)
        case .text:
            paraString = makeBodyAttrString(text, styles: styles, theme: theme, isTranslated: isTranslated)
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
        styles: LayoutStyles,
        theme: ReaderTheme
    ) -> NSMutableAttributedString {
        let result = NSMutableAttributedString()
        
        // Original text styling - smaller and grey
        let mainFont: UIFont
        switch type {
        case .header: mainFont = styles.headerFont
        case .subtitle: mainFont = styles.subtitleFont
        case .text: mainFont = styles.bodyFont
        }
        
        // Derive original font (0.75x scale)
        let originalFontSize = mainFont.pointSize * 0.75
        let originalFont = mainFont.withSize(originalFontSize)
        let originalColor = theme.uiTextColor.withAlphaComponent(0.5)
        
        let originalStyle = NSMutableParagraphStyle()
        originalStyle.alignment = type == .header || type == .subtitle ? .center : .justified
        originalStyle.paragraphSpacing = 4
        originalStyle.lineSpacing = styles.bodyStyle.lineSpacing * 0.8
        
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
        // We reuse the pre-calculated styles
        let translationFont = mainFont
        let translationColor = blendColors(theme.uiTextColor, with: theme.uiTintColor, ratio: 0.15)
        
        let translationStyle: NSParagraphStyle
        switch type {
        case .header: translationStyle = styles.headerStyle
        case .subtitle: translationStyle = styles.subtitleStyle
        case .text: translationStyle = styles.bodyStyle
        }
        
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
    
    
    private nonisolated func makeHeaderAttrString(_ text: String, styles: LayoutStyles, theme: ReaderTheme, isTranslated: Bool = false) -> NSMutableAttributedString {
        let font = styles.headerFont
        let paragraphStyle = styles.headerStyle
        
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
    
    private nonisolated func makeSubtitleAttrString(_ text: String, styles: LayoutStyles, theme: ReaderTheme, isTranslated: Bool = false) -> NSMutableAttributedString {
        let font = styles.subtitleFont
        let paragraphStyle = styles.subtitleStyle
        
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
    
    private nonisolated func makeBodyAttrString(_ text: String, styles: LayoutStyles, theme: ReaderTheme, isTranslated: Bool = false) -> NSMutableAttributedString {
        let font = styles.bodyFont
        let paragraphStyle = styles.bodyStyle
        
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

    private nonisolated func prepareGlossaryLemmas(from glossary: [String: String]) -> [String: String] {
        let tagger = NLTagger(tagSchemes: [.lemma])
        var lemmaMap: [String: String] = [:]
        
        for (term, translation) in glossary {
            // We only lemmatize single words for primary matching
            // For phrases, we rely on regex fallback in applyGlossaryHighlighting
            let items = [term, translation]
            for item in items {
                if item.count < 2 || item.contains(" ") { continue }
                
                tagger.string = item
                let (tag, _) = tagger.tag(at: item.startIndex, unit: .word, scheme: .lemma)
                let lemma = tag?.rawValue.lowercased() ?? item.lowercased()
                lemmaMap[lemma] = term // Map back to original glossary key
            }
        }
        return lemmaMap
    }
}
