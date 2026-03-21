import UIKit
import SwiftUI
import os
import NaturalLanguage

enum ParagraphUpdateAction {
    case translate(String)
    case revert
}

actor TextLayoutEngine {
    struct PagedLayoutResult: Sendable {
        let attributedString: NSAttributedString
        let pages: [RenderPage]
        let paragraphRanges: [NSRange]
        let paragraphIndexMap: [UUID: Int]
    }
    
    struct ScrollPagedLayoutResult: Sendable {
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
    
    private var layoutCache: [LayoutCacheKey: PagedLayoutResult] = [:]
    private let maxCacheSize = 3
    
    func clearCache() {
        layoutCache.removeAll()
    }
    
    // MARK: - Isolated Cache Access
    func getCachedLayout(for key: LayoutCacheKey) -> PagedLayoutResult? {
        return layoutCache[key]
    }
    
    func setCachedLayout(_ result: PagedLayoutResult, for key: LayoutCacheKey) {
        layoutCache[key] = result
        if layoutCache.count > maxCacheSize {
            layoutCache.removeValue(forKey: layoutCache.keys.first!)
        }
    }
    
    nonisolated func layoutBook(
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
        onInitialPagesReady: (@Sendable (PagedLayoutResult) -> Void)? = nil
    ) async -> PagedLayoutResult {
        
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
        
        if let cached = await getCachedLayout(for: cacheKey) {
            Log.layout.debug("Using cached layout (\(cached.pages.count) pages)")
            return cached
        }
        
        let lemmaMap = prepareGlossaryLemmas(from: glossary)
        
        Log.layout.debug("Computing layout for \(content.paragraphs.count) paragraphs...")
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // Yield to allow other tasks to proceed before heavy work
        await Task.yield()
        if Task.isCancelled {
            return PagedLayoutResult(attributedString: NSAttributedString(), pages: [], paragraphRanges: [], paragraphIndexMap: [:])
        }
        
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
            let result = PagedLayoutResult(
                attributedString: fullText,
                pages: cached.pages,
                paragraphRanges: paragraphRanges,
                paragraphIndexMap: paragraphIndexMap
            )
            await setCachedLayout(result, for: cacheKey)
            let elapsed = CFAbsoluteTimeGetCurrent() - startTime
            Log.layout.info("Loaded from persistent cache - \(cached.pages.count) pages in \(String(format: "%.2f", elapsed))s")
            return result
        }
        
        // Use local storage for calculation (TextKit 2)
        let textStorage = NSTextStorage(attributedString: fullText)
        let contentStorage = NSTextContentStorage()
        contentStorage.textStorage = textStorage
        
        let layoutManager = NSTextLayoutManager()
        contentStorage.addTextLayoutManager(layoutManager)
        
        let horizontalPadding: CGFloat = 20
        let verticalPadding: CGFloat = 20
        
        let contentWidth = max(pageSize.width - safeAreaInsets.left - safeAreaInsets.right - (horizontalPadding * 2), 100)
        let contentHeight = max(pageSize.height - safeAreaInsets.top - safeAreaInsets.bottom - (verticalPadding * 2), 100)
        
        // Single infinite text container for TextKit 2 pagination
        let textContainer = NSTextContainer(size: CGSize(width: contentWidth, height: .greatestFiniteMagnitude))
        textContainer.lineFragmentPadding = 0
        textContainer.lineBreakMode = .byWordWrapping
        layoutManager.textContainer = textContainer
        
        let contentInsets = UIEdgeInsets(
            top: safeAreaInsets.top + verticalPadding,
            left: safeAreaInsets.left + horizontalPadding,
            bottom: safeAreaInsets.bottom + verticalPadding,
            right: safeAreaInsets.right + horizontalPadding
        )
        
        var pages: [RenderPage] = []
        var pageIndex = 0
        var pageStartLocation = 0
        var currentYOffset: CGFloat = 0
        var yieldedInitial = false
        
        // Capture context cleanly to avoid Sendable warnings if the closure captures anything weird
        let addPage: (Int) -> Void = { endLoc in
            let pageRange = NSRange(location: pageStartLocation, length: endLoc - pageStartLocation)
            guard pageRange.length > 0 else { return }
            
            var startIdx = 0
            var endIdx = 0
            if let startId = textStorage.attribute(.paragraphId, at: pageRange.location, effectiveRange: nil) as? UUID {
                startIdx = paragraphIndexMap[startId] ?? 0
            }
            
            let boundEndLoc = min(max(pageRange.location, pageRange.location + pageRange.length - 1), textStorage.length - 1)
            if boundEndLoc >= 0, let endId = textStorage.attribute(.paragraphId, at: boundEndLoc, effectiveRange: nil) as? UUID {
                endIdx = paragraphIndexMap[endId] ?? 0
            }
            
            pages.append(RenderPage(
                id: pageIndex,
                range: pageRange,
                contentInsets: contentInsets,
                startParagraphIndex: startIdx,
                endParagraphIndex: endIdx
            ))
            
            pageIndex += 1
            pageStartLocation = endLoc
            currentYOffset = 0
        }
        
        var currentFragmentStartLocation = layoutManager.documentRange.location
        var isCompleted = false

        while !isCompleted {
            if Task.isCancelled {
                Log.layout.debug("Pagination cancelled at page \(pageIndex)")
                break
            }
            
            var batchCount = 0
            var newStartLocation: NSTextLocation?
            
            layoutManager.enumerateTextLayoutFragments(from: currentFragmentStartLocation, options: [.ensuresLayout]) { fragment in
                let fragLoc = contentStorage.offset(from: contentStorage.documentRange.location, to: fragment.rangeInElement.location)
                
                if currentYOffset + fragment.layoutFragmentFrame.height <= contentHeight {
                    currentYOffset += fragment.layoutFragmentFrame.height
                } else {
                    var lineLoc = fragLoc
                    for line in fragment.textLineFragments {
                        let lineHeight = line.typographicBounds.height
                        
                        // Prevent infinite loop if a line gets arbitrarily tall
                        let effectiveLineHeight = min(lineHeight, contentHeight)
                        
                        if currentYOffset + effectiveLineHeight > contentHeight && currentYOffset > 0 {
                            addPage(lineLoc)
                            currentYOffset = effectiveLineHeight
                        } else {
                            currentYOffset += effectiveLineHeight
                        }
                        lineLoc += line.characterRange.length
                    }
                    
                    let linesHeight = fragment.textLineFragments.reduce(0) { $0 + min($1.typographicBounds.height, contentHeight) }
                    let remainingSpace = fragment.layoutFragmentFrame.height - linesHeight
                    if remainingSpace > 0 {
                        currentYOffset += remainingSpace
                    }
                }
                
                batchCount += 1
                if batchCount >= 100 {
                    newStartLocation = fragment.rangeInElement.endLocation
                    return false
                }
                return true
            }
            
            if let nextStart = newStartLocation, currentFragmentStartLocation.compare(nextStart) == .orderedAscending {
                currentFragmentStartLocation = nextStart
                
                if !yieldedInitial && pages.count >= 10 {
                    yieldedInitial = true
                    let partialResult = PagedLayoutResult(
                        attributedString: fullText,
                        pages: pages,
                        paragraphRanges: paragraphRanges,
                        paragraphIndexMap: paragraphIndexMap
                    )
                    if let onReady = onInitialPagesReady {
                        Task { onReady(partialResult) }
                    }
                }
                
                await Task.yield()
            } else {
                isCompleted = true
            }
        }
        
        if pageStartLocation < textStorage.length {
            addPage(textStorage.length)
        }
        
        // Cleanup: remove layout manager to clear memory
        contentStorage.removeTextLayoutManager(layoutManager)
        
        let result = PagedLayoutResult(
            attributedString: fullText, // Return immutable string
            pages: pages,
            paragraphRanges: paragraphRanges,
            paragraphIndexMap: paragraphIndexMap
        )
        
        await setCachedLayout(result, for: cacheKey)
        
        PaginationCacheManager.shared.save(
            pages: pages,
            paragraphRanges: paragraphRanges,
            paragraphIndexMap: paragraphIndexMap,
            for: cacheKey
        )
        
        let elapsed = CFAbsoluteTimeGetCurrent() - startTime
        Log.layout.info("Layout complete - \(pages.count) pages in \(String(format: "%.2f", elapsed))s")
        
        return result
    }
    
    /// Recalculates page boundaries from existing TextStorage without rebuilding attributed text.
    /// Much faster than full layoutBook - used for incremental translation updates.
    nonisolated func recalculatePages(
        attributedString: NSAttributedString,
        paragraphRanges: [NSRange],
        paragraphIndexMap: [UUID: Int],
        pageSize: CGSize,
        safeAreaInsets: UIEdgeInsets = .zero
    ) -> [RenderPage] {
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // Create local storage for calculation (TextKit 2)
        let textStorage = NSTextStorage(attributedString: attributedString)
        let contentStorage = NSTextContentStorage()
        contentStorage.textStorage = textStorage
        
        let layoutManager = NSTextLayoutManager()
        contentStorage.addTextLayoutManager(layoutManager)
        
        let horizontalPadding: CGFloat = 20
        let verticalPadding: CGFloat = 20
        
        let contentWidth = max(pageSize.width - safeAreaInsets.left - safeAreaInsets.right - (horizontalPadding * 2), 100)
        let contentHeight = max(pageSize.height - safeAreaInsets.top - safeAreaInsets.bottom - (verticalPadding * 2), 100)
        
        let textContainer = NSTextContainer(size: CGSize(width: contentWidth, height: .greatestFiniteMagnitude))
        textContainer.lineFragmentPadding = 0
        textContainer.lineBreakMode = .byWordWrapping
        layoutManager.textContainer = textContainer
        
        let contentInsets = UIEdgeInsets(
            top: safeAreaInsets.top + verticalPadding,
            left: safeAreaInsets.left + horizontalPadding,
            bottom: safeAreaInsets.bottom + verticalPadding,
            right: safeAreaInsets.right + horizontalPadding
        )
        
        var pages: [RenderPage] = []
        var pageIndex = 0
        var pageStartLocation = 0
        var currentYOffset: CGFloat = 0
        
        let addPage: (Int) -> Void = { endLoc in
            let pageRange = NSRange(location: pageStartLocation, length: endLoc - pageStartLocation)
            guard pageRange.length > 0 else { return }
            
            var startIdx = 0
            var endIdx = 0
            if let startId = textStorage.attribute(.paragraphId, at: pageRange.location, effectiveRange: nil) as? UUID {
                startIdx = paragraphIndexMap[startId] ?? 0
            }
            
            let boundEndLoc = min(max(pageRange.location, pageRange.location + pageRange.length - 1), textStorage.length - 1)
            if boundEndLoc >= 0, let endId = textStorage.attribute(.paragraphId, at: boundEndLoc, effectiveRange: nil) as? UUID {
                endIdx = paragraphIndexMap[endId] ?? 0
            }
            
            pages.append(RenderPage(
                id: pageIndex,
                range: pageRange,
                contentInsets: contentInsets,
                startParagraphIndex: startIdx,
                endParagraphIndex: endIdx
            ))
            
            pageIndex += 1
            pageStartLocation = endLoc
            currentYOffset = 0
        }
        
        // Make sure it lays out fully
        layoutManager.ensureLayout(for: layoutManager.documentRange)
        
        layoutManager.enumerateTextLayoutFragments(from: layoutManager.documentRange.location, options: [.ensuresLayout]) { fragment in
            let fragLoc = contentStorage.offset(from: contentStorage.documentRange.location, to: fragment.rangeInElement.location)
            
            if currentYOffset + fragment.layoutFragmentFrame.height <= contentHeight {
                currentYOffset += fragment.layoutFragmentFrame.height
            } else {
                var lineLoc = fragLoc
                for line in fragment.textLineFragments {
                    let lineHeight = line.typographicBounds.height
                    let effectiveLineHeight = min(lineHeight, contentHeight)
                    
                    if currentYOffset + effectiveLineHeight > contentHeight && currentYOffset > 0 {
                        addPage(lineLoc)
                        currentYOffset = effectiveLineHeight
                    } else {
                        currentYOffset += effectiveLineHeight
                    }
                    lineLoc += line.characterRange.length
                }
                
                let linesHeight = fragment.textLineFragments.reduce(0) { $0 + min($1.typographicBounds.height, contentHeight) }
                let remainingSpace = fragment.layoutFragmentFrame.height - linesHeight
                if remainingSpace > 0 {
                    currentYOffset += remainingSpace
                }
            }
            return true
        }
        
        if pageStartLocation < textStorage.length {
            addPage(textStorage.length)
        }
        
        // Cleanup memory
        contentStorage.removeTextLayoutManager(layoutManager)
        
        let elapsed = CFAbsoluteTimeGetCurrent() - startTime
        Log.layout.info("Page recalculation - \(pages.count) pages in \(String(format: "%.3f", elapsed))s")
        
        return pages
    }
    
    nonisolated func layoutBookV2(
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
    ) async -> ScrollPagedLayoutResult {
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
        
        return ScrollPagedLayoutResult(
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

