import SwiftUI
import Combine
import SwiftData
import os

@Observable
@MainActor
class ReaderViewModel {
    let book: Book
    private var bookManager: BookManager?
    private var annotationService: AnnotationService?
    
    // Dependencies
    private let paginationController = PaginationController()
    
    // MARK: - Core State
    var bookContent: BookContent? {
        didSet {
            paginationController.bookContent = bookContent
        }
    }
    var isLoading = true
    
    // MARK: - Navigation State
    var currentVisibleIndex: Int = 0
    var currentPageIndex: Int = 0
    var scrollTarget: Int?
    var searchQuery: String?
    var heldParagraphId: UUID? = nil
    
    // MARK: - UI Control State
    var showControls = true
    var showSettings = false
    var showTOC = false
    var showGlossary = false
    var showTranslationMode = false
    var showAnnotationsList = false
    
    // MARK: - Annotations State
    var annotationHighlights: [UUID: [AnnotationHighlight]] = [:]
    
    // MARK: - Settings (Dynamic)
    private var fontSize: Double { UserSettingsService.shared.fontSize }
    private var fontDesign: ReaderFont { ReaderFont(rawValue: UserSettingsService.shared.fontDesignRaw) ?? .newYork }
    private var lineSpacing: Double { UserSettingsService.shared.lineSpacing }
    private var paragraphSpacing: Double { UserSettingsService.shared.paragraphSpacing }
    private var isPagedMode: Bool { UserSettingsService.shared.isPagedMode }
    
    // MARK: - Pagination Facade
    var pages: [RenderPage] { paginationController.pages }
    var isPaginationCalculating: Bool { paginationController.isPaginationCalculating }
    var paginationStatusMessage: String { paginationController.paginationStatusMessage }
    var unifiedTextStorage: NSTextStorage? { paginationController.unifiedTextStorage }
    var paragraphRanges: [NSRange] { paginationController.paragraphRanges }
    var paragraphIndexMap: [UUID: Int] { paginationController.paragraphIndexMap }
    var pagedTextStorage: NSTextStorage? { paginationController.pagedTextStorage }
    var updateVersion: Int { paginationController.updateVersion }
    
    // MARK: - Init
    
    init(book: Book) {
        self.book = book
    }
    
    // MARK: - Setup & Loading
    
    func setup(bookManager: BookManager) {
        self.bookManager = bookManager
    }
    
    func setupAnnotationService(modelContainer: ModelContainer) {
        self.annotationService = AnnotationService(modelContainer: modelContainer)
    }
    
    func loadAnnotations() {
        guard let service = annotationService else { return }
        do {
            annotationHighlights = try service.buildHighlightMap(for: book.id)
        } catch {
            Log.error("Failed to build highlight map: \(error.localizedDescription)", category: Log.database)
            annotationHighlights = [:]
        }
    }
    
    func loadBook() async {
        guard bookContent == nil else { return }
        guard let bookManager = bookManager else { return }
        isLoading = true
        
        let content = await bookManager.loadContent(for: book)
        
        if let content {
            self.bookContent = content
            self.restorePosition()
            
            // Save with paragraphId for reliable next restoration
            saveProgressInternal(currentVisibleIndex)
        }
        self.isLoading = false
    }
    
    private func restorePosition() {
        // Try UUID-based restoration first (stable across re-parsing)
        if let savedId = book.lastReadParagraphId,
           let resolvedIndex = bookContent?.paragraphs.firstIndex(where: { $0.id == savedId }) {
            self.currentVisibleIndex = resolvedIndex
            Log.general.debug("Restored position via paragraphId to index \(resolvedIndex)")
        } else {
            // Fallback to numeric index
            let total = bookContent?.paragraphs.count ?? 0
            self.currentVisibleIndex = min(book.lastReadPosition, max(0, total - 1))
        }
        // Set scroll target for immediate navigation in scroll mode
        self.scrollTarget = self.currentVisibleIndex
    }
    
    // MARK: - Layout & Pagination Wrappers
    
    func rePaginate(size: CGSize, safeArea: UIEdgeInsets, theme: ReaderTheme, translations: [UUID: String] = [:], displayMode: TranslationDisplayMode = .replace, glossary: [String: String] = [:]) {
        guard isPagedMode else { return }
        
        Task { [weak self] in
            guard let self = self else { return }
            
            let targetPara = self.currentVisibleIndex
            
            await self.paginationController.calculatePages(
                size: size,
                safeArea: safeArea,
                theme: theme,
                translations: translations,
                displayMode: displayMode,
                fontSize: self.fontSize,
                fontDesign: self.fontDesign,
                lineSpacing: self.lineSpacing,
                paragraphSpacing: self.paragraphSpacing,
                searchQuery: self.searchQuery,
                glossary: glossary,
                currentVisibleIndex: targetPara
            )
            
            if !self.paginationController.pages.isEmpty {
                self.navigateToParagraph(targetPara, isPagedMode: true)
            }
        }
    }
    
    func ensureContentForMode(theme: ReaderTheme, translations: [UUID: String], displayMode: TranslationDisplayMode, size: CGSize, safeArea: UIEdgeInsets, forceRebuild: Bool = false, glossary: [String: String] = [:]) async {
        await paginationController.ensureContentForMode(
            currentVisibleIndex: self.currentVisibleIndex,
            isPagedMode: self.isPagedMode,
            theme: theme,
            translations: translations,
            displayMode: displayMode,
            size: size,
            safeArea: safeArea,
            fontSize: self.fontSize,
            fontDesign: self.fontDesign,
            lineSpacing: self.lineSpacing,
            paragraphSpacing: self.paragraphSpacing,
            searchQuery: self.searchQuery,
            forceRebuild: forceRebuild,
            glossary: glossary,
            annotations: self.annotationHighlights,
            onRestorePageIndex: { [weak self] in
                self?.restorePageIndex()
            },
            onScrollTarget: { [weak self] target in
                self?.scrollTarget = target
            }
        )
    }
    
    func prepareUnifiedContent(theme: ReaderTheme, translations: [UUID: String] = [:], displayMode: TranslationDisplayMode = .replace, showLoading: Bool = true, glossary: [String: String] = [:]) async {
        await paginationController.prepareUnifiedContent(
            theme: theme,
            translations: translations,
            displayMode: displayMode,
            fontSize: self.fontSize,
            fontDesign: self.fontDesign,
            lineSpacing: self.lineSpacing,
            paragraphSpacing: self.paragraphSpacing,
            searchQuery: self.searchQuery,
            showLoading: showLoading,
            glossary: glossary
        )
    }
    
    func applyTranslationUpdates(newTranslations: [UUID: String], theme: ReaderTheme, displayMode: TranslationDisplayMode, glossary: [String: String] = [:]) async {
        await paginationController.applyTranslationUpdates(
            newTranslations: newTranslations,
            theme: theme,
            displayMode: displayMode,
            isPagedMode: self.isPagedMode,
            fontSize: self.fontSize,
            fontDesign: self.fontDesign,
            lineSpacing: self.lineSpacing,
            paragraphSpacing: self.paragraphSpacing,
            searchQuery: self.searchQuery,
            glossary: glossary,
            onRestorePageIndex: { [weak self] in
                self?.restorePageIndex()
            }
        )
    }
    
    func refreshAnnotationForParagraph(_ paragraphId: UUID, theme: ReaderTheme, displayMode: TranslationDisplayMode, glossary: [String: String], currentTranslations: [UUID: String]) {
        paginationController.refreshParagraphAnnotations(
            paragraphId: paragraphId,
            theme: theme,
            displayMode: displayMode,
            isPagedMode: self.isPagedMode,
            fontSize: self.fontSize,
            fontDesign: self.fontDesign,
            lineSpacing: self.lineSpacing,
            paragraphSpacing: self.paragraphSpacing,
            searchQuery: self.searchQuery,
            glossary: glossary,
            currentTranslations: currentTranslations,
            annotations: self.annotationHighlights
        )
    }
    
    func setHeldParagraph(_ id: UUID?, theme: ReaderTheme, displayMode: TranslationDisplayMode, glossary: [String: String], currentTranslations: [UUID: String]) async {
        guard heldParagraphId != id else { return }
        
        let oldHeldId = heldParagraphId
        self.heldParagraphId = id
        
        await paginationController.setHeldParagraph(
            id,
            oldHeldId: oldHeldId,
            theme: theme,
            displayMode: displayMode,
            isPagedMode: self.isPagedMode,
            fontSize: self.fontSize,
            fontDesign: self.fontDesign,
            lineSpacing: self.lineSpacing,
            paragraphSpacing: self.paragraphSpacing,
            searchQuery: self.searchQuery,
            glossary: glossary,
            currentTranslations: currentTranslations
        )
    }
    
    // MARK: - Navigation Logic
    
    private func restorePageIndex() {
        if let idx = paginationController.pages.firstIndex(where: { $0.startParagraphIndex <= currentVisibleIndex && $0.endParagraphIndex >= currentVisibleIndex }) {
            currentPageIndex = idx
        } else {
            if let idx = paginationController.pages.firstIndex(where: { $0.startParagraphIndex >= currentVisibleIndex }) {
                currentPageIndex = idx
            } else {
                currentPageIndex = max(0, paginationController.pages.count - 1)
            }
        }
    }
    
    func navigateToParagraph(_ index: Int, isPagedMode: Bool) {
        currentVisibleIndex = index
        saveProgressInternal(index)
        
        if isPagedMode {
            if let pageIdx = paginationController.findPageIndex(forParagraph: index) {
                currentPageIndex = pageIdx
            } else {
                currentPageIndex = max(0, paginationController.pages.count - 1)
            }
        } else {
            scrollTarget = index
        }
    }
    
    func navigateToChapter(_ chapterIndex: Int, paragraphIndex: Int, isPagedMode: Bool) {
        currentVisibleIndex = paragraphIndex
        saveProgressInternal(paragraphIndex)
        
        if isPagedMode {
            if let cachedPageIdx = paginationController.chapterToPageIndex[chapterIndex] {
                currentPageIndex = cachedPageIdx
            } else if let pageIdx = paginationController.findPageIndex(forParagraph: paragraphIndex) {
                currentPageIndex = pageIdx
                paginationController.cacheChapterPage(chapterIndex: chapterIndex, pageIndex: pageIdx)
            } else {
                currentPageIndex = max(0, paginationController.pages.count - 1)
            }
        } else {
            scrollTarget = paragraphIndex
        }
    }
    
    func onPageChanged(newIndex: Int) {
        if !paginationController.pages.isEmpty && newIndex < paginationController.pages.count {
            let page = paginationController.pages[newIndex]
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
        let paragraphId: UUID?
        if let content = bookContent, index >= 0, index < content.paragraphs.count {
            paragraphId = content.paragraphs[index].id
        } else {
            paragraphId = nil
        }
        bookManager?.saveProgress(for: book.id, position: index, total: total, paragraphId: paragraphId)
    }
    
    func onDisappear() {
        bookManager?.forceSave()
    }
}

