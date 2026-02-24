import SwiftUI
import Combine

@MainActor
class PaginationController: ObservableObject {
    private let textLayoutEngine = TextLayoutEngine()
    
    @Published var bookContent: BookContent?
    @Published var pages: [RenderPage] = []
    @Published var isPaginationCalculating = false
    @Published var paginationStatusMessage: String = ""
    @Published var updateVersion: Int = 0
    
    private var calculationTask: Task<Void, Never>?
    
    @Published var unifiedTextStorage: NSTextStorage?
    @Published var paragraphRanges: [NSRange] = []
    var paragraphIndexMap: [UUID: Int] = [:]
    
    private(set) var pagedTextStorage: NSTextStorage?
    private(set) var appliedTranslations: Set<UUID> = [] 
    private(set) var appliedGlossary: [String: String] = [:]
    
    private var lastPageSize: CGSize = .zero
    private var lastSafeArea: UIEdgeInsets = .zero
    
    // Annotation highlight data for rendering
    private(set) var annotations: [UUID: [AnnotationHighlight]] = [:]
    
    // Smart Chapter Navigation Index
    private(set) var chapterToPageIndex: [Int: Int] = [:]
    
    func ensureContentForMode(
        currentVisibleIndex: Int,
        isPagedMode: Bool,
        theme: ReaderTheme,
        translations: [UUID: String],
        displayMode: TranslationDisplayMode,
        size: CGSize,
        safeArea: UIEdgeInsets,
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double,
        searchQuery: String?,
        forceRebuild: Bool = false,
        glossary: [String: String] = [:],
        annotations: [UUID: [AnnotationHighlight]] = [:],
        onRestorePageIndex: () -> Void,
        onScrollTarget: (Int) -> Void
    ) async {
        self.annotations = annotations
        self.lastPageSize = size
        self.lastSafeArea = safeArea
        
        if isPagedMode {
            if forceRebuild || pages.isEmpty || pagedTextStorage == nil {
                await calculatePages(size: size, safeArea: safeArea, theme: theme, translations: translations, displayMode: displayMode, fontSize: fontSize, fontDesign: fontDesign, lineSpacing: lineSpacing, paragraphSpacing: paragraphSpacing, searchQuery: searchQuery, glossary: glossary, annotations: annotations, currentVisibleIndex: currentVisibleIndex)
            }
            onRestorePageIndex()
        } else {
            if forceRebuild || unifiedTextStorage == nil {
                await prepareUnifiedContent(theme: theme, translations: translations, displayMode: displayMode, fontSize: fontSize, fontDesign: fontDesign, lineSpacing: lineSpacing, paragraphSpacing: paragraphSpacing, searchQuery: searchQuery, glossary: glossary, annotations: annotations)
            }
            onScrollTarget(currentVisibleIndex)
        }
    }
    
    func calculatePages(
        size: CGSize,
        safeArea: UIEdgeInsets,
        theme: ReaderTheme,
        translations: [UUID: String] = [:],
        displayMode: TranslationDisplayMode = .replace,
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double,
        searchQuery: String?,
        glossary: [String: String] = [:],
        annotations: [UUID: [AnnotationHighlight]] = [:],
        currentVisibleIndex: Int
    ) async {
        calculationTask?.cancel()
        
        let task = Task.detached(priority: .userInitiated) { [weak self] in
            guard let self = self, let content = await self.bookContent else { return }
            
            await MainActor.run {
                self.isPaginationCalculating = true
                self.paginationStatusMessage = String(localized: "Верстка \(content.paragraphs.count) параграфов...")
            }
            
            let result = await self.textLayoutEngine.layoutBook(
                content: content,
                fontSize: fontSize,
                fontDesign: fontDesign,
                lineSpacing: lineSpacing,
                paragraphSpacing: paragraphSpacing,
                isPagedMode: true,
                theme: theme,
                pageSize: size,
                safeAreaInsets: safeArea,
                translations: translations,
                displayMode: displayMode,
                glossary: glossary,
                searchQuery: searchQuery,
                annotations: annotations,
                onInitialPagesReady: { @Sendable [weak self] partialResult in
                    Task { @MainActor in
                        guard let self = self else { return }
                        // Don't apply initial pages if a new task started
                        if Task.isCancelled { return }
                        
                        self.pagedTextStorage = NSTextStorage(attributedString: partialResult.attributedString)
                        self.pages = partialResult.pages
                        self.paragraphRanges = partialResult.paragraphRanges
                        self.paragraphIndexMap = partialResult.paragraphIndexMap
                        self.appliedTranslations = Set(translations.keys)
                        self.paginationStatusMessage = ""
                        self.isPaginationCalculating = false
                        
                        self.buildChapterIndex()
                        self.appliedGlossary = glossary
                    }
                }
            )
            
            if Task.isCancelled { return }
            
            // Assign result back on main actor
            await MainActor.run {
                self.pagedTextStorage = NSTextStorage(attributedString: result.attributedString)
                self.pages = result.pages
                self.paragraphRanges = result.paragraphRanges
                self.paragraphIndexMap = result.paragraphIndexMap
                self.appliedTranslations = Set(translations.keys)
                self.paginationStatusMessage = ""
                self.isPaginationCalculating = false
                
                self.buildChapterIndex()
                self.appliedGlossary = glossary
            }
        }
        
        self.calculationTask = task
        await task.value
    }
    
    func prepareUnifiedContent(
        theme: ReaderTheme,
        translations: [UUID: String] = [:],
        displayMode: TranslationDisplayMode = .replace,
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double,
        searchQuery: String?,
        showLoading: Bool = true,
        glossary: [String: String] = [:],
        annotations: [UUID: [AnnotationHighlight]] = [:]
    ) async {
        guard let content = bookContent else { return }
        
        if showLoading {
            isPaginationCalculating = true
            paginationStatusMessage = String(localized: "Подготовка текста...")
        }
        
        // Detach layout to avoid blocking main thread
        await Task.detached(priority: .userInitiated) { [weak self] in
            guard let self = self else { return }
            let result = await self.textLayoutEngine.layoutBookV2(
                content: content,
                fontSize: fontSize,
                fontDesign: fontDesign,
                lineSpacing: lineSpacing,
                paragraphSpacing: paragraphSpacing,
                theme: theme,
                translations: translations,
                displayMode: displayMode,
                glossary: glossary,
                searchQuery: searchQuery,
                annotations: annotations
            )
            
            await MainActor.run {
                self.unifiedTextStorage = NSTextStorage(attributedString: result.attributedString)
                self.paragraphRanges = result.paragraphRanges
                self.paragraphIndexMap = result.paragraphIndexMap
                
                if showLoading {
                    self.paginationStatusMessage = ""
                    self.isPaginationCalculating = false
                }
                
                self.appliedTranslations = Set(translations.keys)
                self.appliedGlossary = glossary
            }
        }.value
    }
    
    func applyTranslationUpdates(
        newTranslations: [UUID: String],
        theme: ReaderTheme,
        displayMode: TranslationDisplayMode,
        isPagedMode: Bool,
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double,
        searchQuery: String?,
        glossary: [String: String] = [:],
        onRestorePageIndex: @escaping @MainActor () -> Void
    ) async {
        guard let content = bookContent else { return }
        
        let storage = isPagedMode ? pagedTextStorage : unifiedTextStorage
        guard let textStorage = storage, !paragraphRanges.isEmpty else { return }
        
        let targetIDs = Set(newTranslations.keys)
        let toAdd = targetIDs.subtracting(appliedTranslations)
        let toRemove = appliedTranslations.subtracting(targetIDs)
        let glossaryChanged = glossary != appliedGlossary
        
        if toAdd.isEmpty && toRemove.isEmpty && !glossaryChanged { return }
        
        if isPagedMode {
            var updates: [(Int, Paragraph, ParagraphUpdateAction)] = []
            
            for id in toAdd {
                if let index = paragraphIndexMap[id], index < content.paragraphs.count {
                    let para = content.paragraphs[index]
                    if let text = newTranslations[id] {
                        updates.append((index, para, .translate(text)))
                    }
                }
            }
            
            for id in toRemove {
                if let index = paragraphIndexMap[id], index < content.paragraphs.count {
                    let para = content.paragraphs[index]
                    updates.append((index, para, .revert))
                }
            }
            
            guard !updates.isEmpty else { return }
            
            await Task.detached(priority: .userInitiated) { [weak self] in
                guard let self = self else { return }
                
                let newRanges = await self.textLayoutEngine.updateParagraphs(
                    in: textStorage,
                    updates: updates,
                    currentRanges: self.paragraphRanges,
                    fontSize: fontSize,
                    fontDesign: fontDesign,
                    lineSpacing: lineSpacing,
                    paragraphSpacing: paragraphSpacing,
                    theme: theme,
                    displayMode: displayMode,
                    glossary: glossary,
                    binaries: content.binaries,
                    searchQuery: searchQuery
                )
                
                let newPages = await self.textLayoutEngine.recalculatePages(
                    attributedString: textStorage,
                    paragraphRanges: newRanges,
                    paragraphIndexMap: self.paragraphIndexMap,
                    pageSize: self.lastPageSize,
                    safeAreaInsets: self.lastSafeArea
                )
                
                await MainActor.run {
                    self.paragraphRanges = newRanges
                    self.pages = newPages
                    self.appliedTranslations = targetIDs
                    self.appliedGlossary = glossary
                    self.updateVersion += 1
                    onRestorePageIndex()
                }
            }.value
            return
        }
        
        var updates: [(Int, Paragraph, ParagraphUpdateAction)] = []
        
        if glossaryChanged {
            for (index, para) in content.paragraphs.enumerated() {
                if let translation = newTranslations[para.id] {
                    updates.append((index, para, .translate(translation)))
                } else {
                    updates.append((index, para, .revert))
                }
            }
        } else {
            for id in toAdd {
                if let index = paragraphIndexMap[id], index < content.paragraphs.count {
                    let para = content.paragraphs[index]
                    if let text = newTranslations[id] {
                        updates.append((index, para, .translate(text)))
                    }
                }
            }
            
            for id in toRemove {
                if let index = paragraphIndexMap[id], index < content.paragraphs.count {
                    let para = content.paragraphs[index]
                    updates.append((index, para, .revert))
                }
            }
        }
        
        guard !updates.isEmpty else { 
            if glossaryChanged { self.appliedGlossary = glossary }
            return 
        }
        
        await Task.detached(priority: .userInitiated) { [weak self] in
            guard let self = self else { return }
            
            let newRanges = await self.textLayoutEngine.updateParagraphs(
                in: textStorage,
                updates: updates,
                currentRanges: self.paragraphRanges,
                fontSize: fontSize,
                fontDesign: fontDesign,
                lineSpacing: lineSpacing,
                paragraphSpacing: paragraphSpacing,
                theme: theme,
                displayMode: displayMode,
                glossary: glossary,
                binaries: content.binaries,
                searchQuery: searchQuery
            )
            
            await MainActor.run {
                self.paragraphRanges = newRanges
                self.appliedTranslations = targetIDs
                self.appliedGlossary = glossary
                self.updateVersion += 1
                
                if isPagedMode {
                    self.pages = Array(self.pages)
                }
            }
        }.value
    }
    
    func setHeldParagraph(
        _ id: UUID?,
        oldHeldId: UUID?,
        theme: ReaderTheme,
        displayMode: TranslationDisplayMode,
        isPagedMode: Bool,
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double,
        searchQuery: String?,
        glossary: [String: String],
        currentTranslations: [UUID: String]
    ) async {
        guard let content = bookContent else { return }
        let storage = isPagedMode ? pagedTextStorage : unifiedTextStorage
        guard let textStorage = storage, !paragraphRanges.isEmpty else { return }
        
        var updates: [(Int, Paragraph, ParagraphUpdateAction)] = []
        
        if let oid = oldHeldId, let index = paragraphIndexMap[oid], index < content.paragraphs.count {
            let para = content.paragraphs[index]
            if let translation = currentTranslations[oid] {
                updates.append((index, para, .translate(translation)))
            } else {
                updates.append((index, para, .revert))
            }
        }
        
        if let nid = id, let index = paragraphIndexMap[nid], index < content.paragraphs.count {
            let para = content.paragraphs[index]
            updates.append((index, para, .revert))
        }
        
        guard !updates.isEmpty else { return }
        
        await Task.detached(priority: .userInitiated) { [weak self] in
            guard let self = self else { return }
            
            let newRanges = await self.textLayoutEngine.updateParagraphs(
                in: textStorage,
                updates: updates,
                currentRanges: self.paragraphRanges,
                fontSize: fontSize,
                fontDesign: fontDesign,
                lineSpacing: lineSpacing,
                paragraphSpacing: paragraphSpacing,
                theme: theme,
                displayMode: displayMode,
                glossary: glossary,
                binaries: content.binaries,
                searchQuery: searchQuery
            )
            
            if isPagedMode {
                let newPages = await self.textLayoutEngine.recalculatePages(
                    attributedString: textStorage,
                    paragraphRanges: newRanges,
                    paragraphIndexMap: self.paragraphIndexMap,
                    pageSize: self.lastPageSize,
                    safeAreaInsets: self.lastSafeArea
                )
                
                await MainActor.run {
                    self.paragraphRanges = newRanges
                    self.updateVersion += 1
                    self.pages = newPages
                }
            } else {
                await MainActor.run {
                    self.paragraphRanges = newRanges
                    self.updateVersion += 1
                }
            }
        }.value
    }
    
    /// Refresh a single paragraph to reflect updated annotations without full rebuild.
    func refreshParagraphAnnotations(
        paragraphId: UUID,
        theme: ReaderTheme,
        displayMode: TranslationDisplayMode,
        isPagedMode: Bool,
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double,
        searchQuery: String?,
        glossary: [String: String],
        currentTranslations: [UUID: String],
        annotations: [UUID: [AnnotationHighlight]]
    ) {
        guard let content = bookContent else { return }
        let storage = isPagedMode ? pagedTextStorage : unifiedTextStorage
        guard let textStorage = storage, !paragraphRanges.isEmpty else { return }
        
        guard let index = paragraphIndexMap[paragraphId], index < content.paragraphs.count else { return }
        
        let para = content.paragraphs[index]
        let action: ParagraphUpdateAction
        if let translation = currentTranslations[para.id] {
            action = .translate(translation)
        } else {
            action = .revert
        }
        
        let updates = [(index, para, action)]
        
        Task.detached(priority: .userInitiated) { [weak self] in
            guard let self = self else { return }
            
            let newRanges = await self.textLayoutEngine.updateParagraphs(
                in: textStorage,
                updates: updates,
                currentRanges: self.paragraphRanges,
                fontSize: fontSize,
                fontDesign: fontDesign,
                lineSpacing: lineSpacing,
                paragraphSpacing: paragraphSpacing,
                theme: theme,
                displayMode: displayMode,
                glossary: glossary,
                binaries: content.binaries,
                searchQuery: searchQuery,
                annotations: annotations
            )
            
            await MainActor.run {
                self.annotations = annotations
                self.paragraphRanges = newRanges
                self.updateVersion += 1
                
                if isPagedMode {
                    self.pages = Array(self.pages)
                }
            }
        }
    }
    
    func findPageIndex(forParagraph paragraphIndex: Int) -> Int? {
        guard !pages.isEmpty else { return nil }
        
        var low = 0
        var high = pages.count - 1
        
        while low <= high {
            let mid = (low + high) / 2
            let page = pages[mid]
            
            if paragraphIndex >= page.startParagraphIndex &&
               paragraphIndex <= page.endParagraphIndex {
                return mid
            } else if paragraphIndex < page.startParagraphIndex {
                high = mid - 1
            } else {
                low = mid + 1
            }
        }
        
        return min(max(0, low), pages.count - 1)
    }
    
    private func buildChapterIndex() {
        guard let content = bookContent else { return }
        chapterToPageIndex.removeAll()
        
        for (chapterIdx, chapter) in content.chapters.enumerated() {
            if let pageIdx = findPageIndex(forParagraph: chapter.startIndex) {
                chapterToPageIndex[chapterIdx] = pageIdx
            }
        }
    }
    
    func cacheChapterPage(chapterIndex: Int, pageIndex: Int) {
        chapterToPageIndex[chapterIndex] = pageIndex
    }
}
