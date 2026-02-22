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
        searchQuery: String? = nil,
        annotations: [UUID: [AnnotationHighlight]] = [:],
        onInitialPagesReady: (@Sendable (LayoutResult) -> Void)? = nil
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
            searchQuery: searchQuery,
            annotations: annotations
        )
        
        if let cached = PaginationCacheManager.shared.load(for: cacheKey) {
            let result = LayoutResult(
                attributedString: fullText,
                pages: cached.pages,
                paragraphRanges: paragraphRanges,
                paragraphIndexMap: paragraphIndexMap
            )
            layoutCache[cacheKey] = result
            let elapsed = CFAbsoluteTimeGetCurrent() - startTime
            Log.layout.info("Loaded from persistent cache - \(cached.pages.count) pages in \(String(format: "%.2f", elapsed))s")
            return result
        }
        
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
        
        var yieldedInitial = false
        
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
            
            if !yieldedInitial && pages.count >= 10 {
                yieldedInitial = true
                let partialResult = LayoutResult(
                    attributedString: fullText,
                    pages: pages,
                    paragraphRanges: paragraphRanges,
                    paragraphIndexMap: paragraphIndexMap
                )
                if let onReady = onInitialPagesReady {
                    Task {
                        onReady(partialResult)
                    }
                }
                await Task.yield()
            }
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
        
        PaginationCacheManager.shared.save(
            pages: pages,
            paragraphRanges: paragraphRanges,
            paragraphIndexMap: paragraphIndexMap,
            for: cacheKey
        )
        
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
        searchQuery: String? = nil,
        annotations: [UUID: [AnnotationHighlight]] = [:]
    ) async -> LayoutResultV2 {
        let lemmaMap = prepareGlossaryLemmas(from: glossary)
        let result = NSMutableAttributedString()
        var indexMap: [UUID: Int] = [:]
        var paragraphRanges: [NSRange] = []
        
        let styles = LayoutStyles(fontSize: fontSize, fontDesign: fontDesign, lineSpacing: lineSpacing, paragraphSpacing: paragraphSpacing)
        
        // Approximate content width. In V2 (Unified), width is dynamic, but we need something for images.
        // Assuming typical screen width if unknown.
        let contentWidth = 350.0 
        
        result.beginEditing()
        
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
                searchQuery: searchQuery,
                annotations: annotations[paragraph.id] ?? []
            )
            
            result.append(paraString)
            paragraphRanges.append(NSRange(location: startLocation, length: paraString.length))
            
            let attributes = paraString.length > 0 ? paraString.attributes(at: 0, effectiveRange: nil) : [:]
            let separator = NSAttributedString(string: "\n", attributes: attributes)
            result.append(separator)
        }
        
        result.endEditing()
        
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
        searchQuery: String? = nil,
        annotations: [UUID: [AnnotationHighlight]] = [:]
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
                searchQuery: searchQuery,
                annotations: annotations[update.paragraph.id] ?? []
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
}

