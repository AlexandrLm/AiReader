import SwiftUI
import Combine

@MainActor
class ReaderViewModel: ObservableObject {
    let book: Book
    private var bookManager: BookManager?
    private let textLayoutEngine = TextLayoutEngine()
    
    @Published var bookContent: BookContent?
    @Published var isLoading = true
    @Published var pages: [RenderPage] = []
    @Published var isPaginationCalculating = false
    @Published var paginationStatusMessage: String = ""
    
    // MARK: - Smart Chapter Navigation Index
    private var chapterToPageIndex: [Int: Int] = [:]
    
    @Published var unifiedTextStorage: NSTextStorage?
    @Published var paragraphRanges: [NSRange] = []
    var paragraphIndexMap: [UUID: Int] = [:]
    
    /// Shared NSTextStorage for paged mode - pages reference this via ranges
    private(set) var pagedTextStorage: NSTextStorage?
    private var appliedTranslations: Set<UUID> = [] 
    private var appliedGlossary: [String: String] = [:]
    
    @Published var currentVisibleIndex: Int = 0
    @Published var currentPageIndex: Int = 0
    @Published var scrollTarget: Int?
    @Published var searchQuery: String?
    @Published var heldParagraphId: UUID? = nil
    
    // MARK: - Reader Settings (Reactive)
    @Published var fontSize: Double = AppConfiguration.ReaderDefaults.fontSize
    @Published var fontDesign: ReaderFont = .newYork
    @Published var lineSpacing: Double = AppConfiguration.ReaderDefaults.lineSpacing
    @Published var paragraphSpacing: Double = AppConfiguration.ReaderDefaults.paragraphSpacing
    @Published var isPagedMode: Bool = AppConfiguration.ReaderDefaults.isPagedMode
    
    private var cancellables = Set<AnyCancellable>()
    
    // Cache layout params for re-pagination
    private var lastPageSize: CGSize = .zero
    private var lastSafeArea: UIEdgeInsets = .zero
    
    @Published var showControls = true
    @Published var showSettings = false
    @Published var showTOC = false
    @Published var showGlossary = false
    @Published var showTranslationMode = false
    
    init(book: Book) {
        self.book = book
        setupSettingsSubscriptions()
    }
    
    private func setupSettingsSubscriptions() {
        let defaults = UserDefaults.standard
        
        // Initial values from UserDefaults
        self.fontSize = defaults.double(forKey: AppConfiguration.UserDefaultsKeys.fontSize)
        if self.fontSize == 0 { self.fontSize = AppConfiguration.ReaderDefaults.fontSize }
        
        if let fontRaw = defaults.string(forKey: AppConfiguration.UserDefaultsKeys.fontDesign),
           let design = ReaderFont(rawValue: fontRaw) {
            self.fontDesign = design
        }
        
        self.lineSpacing = defaults.double(forKey: AppConfiguration.UserDefaultsKeys.lineSpacing)
        if self.lineSpacing == 0 { self.lineSpacing = AppConfiguration.ReaderDefaults.lineSpacing }
        
        self.paragraphSpacing = defaults.double(forKey: AppConfiguration.UserDefaultsKeys.paragraphSpacing)
        if self.paragraphSpacing == 0 { self.paragraphSpacing = AppConfiguration.ReaderDefaults.paragraphSpacing }
        
        if defaults.object(forKey: AppConfiguration.UserDefaultsKeys.isPagedMode) != nil {
            self.isPagedMode = defaults.bool(forKey: AppConfiguration.UserDefaultsKeys.isPagedMode)
        }
        
        // Subscribe to changes
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .sink { [weak self] _ in
                self?.handleUserDefaultsChange()
            }
            .store(in: &cancellables)
    }
    
    private func handleUserDefaultsChange() {
        let defaults = UserDefaults.standard
        let newFontSize = defaults.double(forKey: AppConfiguration.UserDefaultsKeys.fontSize)
        let newFontRaw = defaults.string(forKey: AppConfiguration.UserDefaultsKeys.fontDesign) ?? ""
        let newFontDesign = ReaderFont(rawValue: newFontRaw) ?? .newYork
        let newLineSpacing = defaults.double(forKey: AppConfiguration.UserDefaultsKeys.lineSpacing)
        let newParaSpacing = defaults.double(forKey: AppConfiguration.UserDefaultsKeys.paragraphSpacing)
        let newIsPaged = defaults.bool(forKey: AppConfiguration.UserDefaultsKeys.isPagedMode)
        
        var needsUpdate = false
        
        if fontSize != newFontSize { fontSize = newFontSize; needsUpdate = true }
        if fontDesign != newFontDesign { fontDesign = newFontDesign; needsUpdate = true }
        if lineSpacing != newLineSpacing { lineSpacing = newLineSpacing; needsUpdate = true }
        if paragraphSpacing != newParaSpacing { paragraphSpacing = newParaSpacing; needsUpdate = true }
        
        if isPagedMode != newIsPaged {
            isPagedMode = newIsPaged
            // Mode changes are handled by the view to orchestrate animations
        } else if needsUpdate {
            triggerRecalculate()
        }
    }
    
    private func triggerRecalculate() {
        guard lastPageSize != .zero else { return }
        // We use currentTranslations and theme from ReaderView usually, 
        // but VM needs to know them or we need to pass them.
        // For simplicity, we can let the View trigger re-pagination as it does now via .onChange
        // but and VM will just have the latest values.
    }
    
    func setup(bookManager: BookManager) {
        self.bookManager = bookManager
    }
    
    func loadBook() async {
        guard let bookManager = bookManager else { return }
        isLoading = true
        
        let content = await bookManager.loadContent(for: book)
        
        if let content {
            self.bookContent = content
            self.restorePosition()
            
            // ENSURE: Update lastOpened date immediately
            let total = content.paragraphs.count
            bookManager.saveProgress(for: book.id, position: book.lastReadPosition, total: total)
        }
        self.isLoading = false
    }
    
    private func restorePosition() {
        self.currentVisibleIndex = book.lastReadPosition
    }
    
    func rePaginate(size: CGSize, safeArea: UIEdgeInsets, theme: ReaderTheme, translations: [UUID: String] = [:], displayMode: TranslationDisplayMode = .replace, glossary: [String: String] = [:]) {
        guard isPagedMode else { return }
        
        Task { [weak self] in
            guard let self = self else { return }
            
            let targetPara = self.currentVisibleIndex
            await self.calculatePages(size: size, safeArea: safeArea, theme: theme, translations: translations, displayMode: displayMode, glossary: glossary)
            
            if !self.pages.isEmpty {
                self.navigateToParagraph(targetPara, isPagedMode: true)
            }
        }
    }
    
    /// Synchronizes content with the current reading mode (paged vs scroll).
    func ensureContentForMode(theme: ReaderTheme, translations: [UUID: String], displayMode: TranslationDisplayMode, size: CGSize, safeArea: UIEdgeInsets, forceRebuild: Bool = false, glossary: [String: String] = [:]) async {
        self.lastPageSize = size
        self.lastSafeArea = safeArea
        
        if isPagedMode {
            if forceRebuild || pages.isEmpty || pagedTextStorage == nil {
                await calculatePages(size: size, safeArea: safeArea, theme: theme, translations: translations, displayMode: displayMode, glossary: glossary)
            }
            restorePageIndex()
        } else {
            if forceRebuild || unifiedTextStorage == nil {
                await prepareUnifiedContent(theme: theme, translations: translations, displayMode: displayMode, glossary: glossary)
            }
            scrollTarget = currentVisibleIndex
        }
    }
    
    func calculatePages(size: CGSize, safeArea: UIEdgeInsets, theme: ReaderTheme, translations: [UUID: String] = [:], displayMode: TranslationDisplayMode = .replace, glossary: [String: String] = [:]) async {
        guard let content = bookContent else { return }
        
        isPaginationCalculating = true
        paginationStatusMessage = "Верстка \(content.paragraphs.count) параграфов..."
        
        let result = await textLayoutEngine.layoutBook(
            content: content,
            fontSize: fontSize,
            fontDesign: fontDesign,
            lineSpacing: lineSpacing,
            paragraphSpacing: paragraphSpacing,
            isPagedMode: isPagedMode,
            theme: theme,
            pageSize: size,
            safeAreaInsets: safeArea,
            translations: translations,
            displayMode: displayMode,
            glossary: glossary,
            searchQuery: searchQuery
        )
        
        self.pagedTextStorage = NSTextStorage(attributedString: result.attributedString)
        self.pages = result.pages
        self.paragraphRanges = result.paragraphRanges
        self.paragraphIndexMap = result.paragraphIndexMap
        self.appliedTranslations = Set(translations.keys)
        self.paginationStatusMessage = ""
        self.isPaginationCalculating = false
        
        restorePageIndex()
        buildChapterIndex()
        self.appliedGlossary = glossary
    }
    
    func prepareUnifiedContent(theme: ReaderTheme, translations: [UUID: String] = [:], displayMode: TranslationDisplayMode = .replace, showLoading: Bool = true, glossary: [String: String] = [:]) async {
        guard let content = bookContent else { return }
        
        if showLoading {
            isPaginationCalculating = true
            paginationStatusMessage = "Подготовка текста..."
        }
        
        let result = await textLayoutEngine.layoutBookV2(
            content: content,
            fontSize: fontSize,
            fontDesign: fontDesign,
            lineSpacing: lineSpacing,
            paragraphSpacing: paragraphSpacing,
            theme: theme,
            translations: translations,
            displayMode: displayMode,
            glossary: glossary,
            searchQuery: searchQuery
        )
        
        self.unifiedTextStorage = NSTextStorage(attributedString: result.attributedString)
        self.paragraphRanges = result.paragraphRanges
        self.paragraphIndexMap = result.paragraphIndexMap
        
        if showLoading {
            paginationStatusMessage = ""
            isPaginationCalculating = false
        }
        
        self.appliedTranslations = Set(translations.keys)
        self.appliedGlossary = glossary
    }
    
    /// Applies translation updates incrementally without a full re-layout.
    func applyTranslationUpdates(newTranslations: [UUID: String], theme: ReaderTheme, displayMode: TranslationDisplayMode, glossary: [String: String] = [:]) async {
        guard let content = bookContent else { return }
        
        let storage = isPagedMode ? pagedTextStorage : unifiedTextStorage
        guard let textStorage = storage, !paragraphRanges.isEmpty else { return }
        
        let targetIDs = Set(newTranslations.keys)
        let toAdd = targetIDs.subtracting(appliedTranslations)
        let toRemove = appliedTranslations.subtracting(targetIDs)
        let glossaryChanged = glossary != appliedGlossary
        
        if toAdd.isEmpty && toRemove.isEmpty && !glossaryChanged { return }
        
        // If glossary changed, we might need to update MORE than just translated paragraphs.
        // For efficiency, if glossary changed, we can either:
        // A) Update only paragraphs containing those terms (hard to know which)
        // B) Update all visible paragraphs (better)
        // C) For now, to ensure "it just works", let's include all paragraphs that might be affected
        // or just let the incremental logic handle it if we add them to 'updates'.
        
        if isPagedMode {
            // ...
            // OPTIMIZATION: Incremental update instead of full re-layout
            // 1. Update only changed paragraphs in TextStorage
            // 2. Recalculate page boundaries (faster than full layout)
            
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
            
            // Step 1: Incremental text update (fast)
            let newRanges = textLayoutEngine.updateParagraphs(
                in: textStorage,
                updates: updates,
                currentRanges: paragraphRanges,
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
            self.paragraphRanges = newRanges
            
            // Step 2: Recalculate page boundaries (faster than full layout)
            let newPages = await textLayoutEngine.recalculatePages(
                attributedString: textStorage,
                paragraphRanges: newRanges,
                paragraphIndexMap: paragraphIndexMap,
                pageSize: lastPageSize,
                safeAreaInsets: lastSafeArea
            )
            
            self.pages = newPages
            self.appliedTranslations = targetIDs
            self.appliedGlossary = glossary
            restorePageIndex()
            return
        }
        
        var updates: [(Int, Paragraph, ParagraphUpdateAction)] = []
        
        if glossaryChanged {
            // If glossary changed, we re-process ALL paragraphs to ensure highlighting is updated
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
            // If glossary changed but we had no updates (unlikely if we just added all), 
            // still update the tracking
            if glossaryChanged { self.appliedGlossary = glossary }
            return 
        }
        
        let newRanges = textLayoutEngine.updateParagraphs(
            in: textStorage,
            updates: updates,
            currentRanges: paragraphRanges,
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
        
        self.paragraphRanges = newRanges
        self.appliedTranslations = targetIDs
        self.appliedGlossary = glossary
        
        if isPagedMode {
            self.pages = Array(self.pages)
        }
    }
    
    /// Temporarily reveals original text for a paragraph.
    func setHeldParagraph(_ id: UUID?, theme: ReaderTheme, displayMode: TranslationDisplayMode, glossary: [String: String], currentTranslations: [UUID: String]) async {
        guard heldParagraphId != id else { return }
        
        let oldHeldId = heldParagraphId
        self.heldParagraphId = id
        
        guard let content = bookContent else { return }
        let storage = isPagedMode ? pagedTextStorage : unifiedTextStorage
        guard let textStorage = storage, !paragraphRanges.isEmpty else { return }
        
        var updates: [(Int, Paragraph, ParagraphUpdateAction)] = []
        
        // 1. Restore previous held paragraph to its translated state
        if let oid = oldHeldId, let index = paragraphIndexMap[oid], index < content.paragraphs.count {
            let para = content.paragraphs[index]
            if let translation = currentTranslations[oid] {
                updates.append((index, para, .translate(translation)))
            } else {
                updates.append((index, para, .revert))
            }
        }
        
        // 2. Reveal current held paragraph to original
        if let nid = id, let index = paragraphIndexMap[nid], index < content.paragraphs.count {
            let para = content.paragraphs[index]
            updates.append((index, para, .revert))
        }
        
        guard !updates.isEmpty else { return }
        
        let newRanges = textLayoutEngine.updateParagraphs(
            in: textStorage,
            updates: updates,
            currentRanges: paragraphRanges,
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
        
        self.paragraphRanges = newRanges
        
        if isPagedMode {
            let newPages = await textLayoutEngine.recalculatePages(
                attributedString: textStorage,
                paragraphRanges: newRanges,
                paragraphIndexMap: paragraphIndexMap,
                pageSize: lastPageSize,
                safeAreaInsets: lastSafeArea
            )
            self.pages = newPages
        }
    }
    
    private func restorePageIndex() {
        if let idx = pages.firstIndex(where: { $0.startParagraphIndex <= currentVisibleIndex && $0.endParagraphIndex >= currentVisibleIndex }) {
            currentPageIndex = idx
        } else {
            if let idx = pages.firstIndex(where: { $0.startParagraphIndex >= currentVisibleIndex }) {
                currentPageIndex = idx
            } else {
                currentPageIndex = max(0, pages.count - 1)
            }
        }
    }
    
    func navigateToParagraph(_ index: Int, isPagedMode: Bool) {
        currentVisibleIndex = index
        saveProgressInternal(index)
        
        if isPagedMode {
            if let pageIdx = findPageIndex(forParagraph: index) {
                currentPageIndex = pageIdx
            } else {
                currentPageIndex = max(0, pages.count - 1)
            }
        } else {
            scrollTarget = index
        }
    }
    
    /// Navigate directly to a chapter using pre-computed index for O(1) lookup
    func navigateToChapter(_ chapterIndex: Int, paragraphIndex: Int, isPagedMode: Bool) {
        currentVisibleIndex = paragraphIndex
        saveProgressInternal(paragraphIndex)
        
        if isPagedMode {
            // Try cached O(1) lookup first
            if let cachedPageIdx = chapterToPageIndex[chapterIndex] {
                currentPageIndex = cachedPageIdx
            } else if let pageIdx = findPageIndex(forParagraph: paragraphIndex) {
                // Fallback to binary search O(log n)
                currentPageIndex = pageIdx
                // Cache for future use
                chapterToPageIndex[chapterIndex] = pageIdx
            } else {
                currentPageIndex = max(0, pages.count - 1)
            }
        } else {
            scrollTarget = paragraphIndex
        }
    }
    
    /// O(log n) page lookup using binary search - much faster than linear search for large books
    private func findPageIndex(forParagraph paragraphIndex: Int) -> Int? {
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
        
        // Fallback: return closest valid page
        return min(max(0, low), pages.count - 1)
    }
    
    /// Build chapter-to-page index after pagination for instant chapter navigation
    private func buildChapterIndex() {
        guard let content = bookContent else { return }
        chapterToPageIndex.removeAll()
        
        for (chapterIdx, chapter) in content.chapters.enumerated() {
            if let pageIdx = findPageIndex(forParagraph: chapter.startIndex) {
                chapterToPageIndex[chapterIdx] = pageIdx
            }
        }
    }
    
    func onPageChanged(newIndex: Int) {
        if !pages.isEmpty && newIndex < pages.count {
            let page = pages[newIndex]
            currentVisibleIndex = page.startParagraphIndex
            saveProgressInternal(page.startParagraphIndex)
        }
    }
    
    func onScrollPositionChanged(newIndex: Int) {
        currentVisibleIndex = newIndex
        saveProgressInternal(newIndex)
    }
    
    func saveProgressInternal(_ index: Int) {
        let total = bookContent?.paragraphs.count ?? 0
        bookManager?.saveProgress(for: book.id, position: index, total: total)
    }
    
    func onDisappear() {
        bookManager?.forceSave()
    }
}

