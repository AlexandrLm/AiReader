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
    
    @Published var unifiedTextStorage: NSTextStorage?
    @Published var paragraphRanges: [NSRange] = []
    var paragraphIndexMap: [UUID: Int] = [:]
    
    private var textStorage: NSTextStorage?
    private var appliedTranslations: Set<UUID> = [] 
    
    @Published var currentVisibleIndex: Int = 0
    @Published var currentPageIndex: Int = 0
    @Published var scrollTarget: Int?
    
    @Published var showControls = true
    @Published var showSettings = false
    @Published var showTOC = false
    @Published var showTranslationMode = false
    
    init(book: Book) {
        self.book = book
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
            
            if book.totalParagraphs == 0 {
                let total = content.paragraphs.count
                bookManager.saveProgress(for: book.id, position: book.lastReadPosition, total: total)
            }
        }
        self.isLoading = false
    }
    
    private func restorePosition() {
        self.currentVisibleIndex = book.lastReadPosition
    }
    
    func rePaginate(size: CGSize, safeArea: UIEdgeInsets, settings: ReaderSettings, theme: ReaderTheme, translations: [UUID: String] = [:]) {
        guard settings.isPagedMode else { return }
        
        Task { [weak self] in
            guard let self = self else { return }
            
            let targetPara = self.currentVisibleIndex
            await self.calculatePages(size: size, safeArea: safeArea, settings: settings, theme: theme, translations: translations)
            
            if !self.pages.isEmpty {
                self.navigateToParagraph(targetPara, isPagedMode: true)
            }
        }
    }
    
    /// Synchronizes content with the current reading mode (paged vs scroll).
    func ensureContentForMode(settings: ReaderSettings, theme: ReaderTheme, translations: [UUID: String], size: CGSize, safeArea: UIEdgeInsets, forceRebuild: Bool = false) async {
        if settings.isPagedMode {
            if forceRebuild || pages.isEmpty || textStorage == nil {
                await calculatePages(size: size, safeArea: safeArea, settings: settings, theme: theme, translations: translations)
            }
            restorePageIndex()
        } else {
            if forceRebuild || unifiedTextStorage == nil {
                await prepareUnifiedContent(settings: settings, theme: theme, translations: translations)
            }
            scrollTarget = currentVisibleIndex
        }
    }
    
    func calculatePages(size: CGSize, safeArea: UIEdgeInsets, settings: ReaderSettings, theme: ReaderTheme, translations: [UUID: String] = [:]) async {
        guard let content = bookContent else { return }
        
        isPaginationCalculating = true
        paginationStatusMessage = "Верстка \(content.paragraphs.count) параграфов..."
        
        let result = await textLayoutEngine.layoutBook(
            content: content,
            settings: settings,
            theme: theme,
            pageSize: size,
            safeAreaInsets: safeArea,
            translations: translations
        )
        
        self.textStorage = result.textStorage
        self.pages = result.pages
        self.paragraphRanges = result.paragraphRanges
        self.paragraphIndexMap = result.paragraphIndexMap
        self.appliedTranslations = Set(translations.keys)
        self.paginationStatusMessage = ""
        self.isPaginationCalculating = false
        
        restorePageIndex()
    }
    
    func prepareUnifiedContent(settings: ReaderSettings, theme: ReaderTheme, translations: [UUID: String] = [:], showLoading: Bool = true) async {
        guard let content = bookContent else { return }
        
        if showLoading {
            isPaginationCalculating = true
            paginationStatusMessage = "Подготовка текста..."
        }
        
        let result = await textLayoutEngine.layoutBookV2(
            content: content,
            settings: settings,
            theme: theme,
            translations: translations
        )
        
        self.unifiedTextStorage = result.textStorage
        self.paragraphRanges = result.paragraphRanges
        self.paragraphIndexMap = result.paragraphIndexMap
        
        if showLoading {
            paginationStatusMessage = ""
            isPaginationCalculating = false
        }
        
        self.appliedTranslations = Set(translations.keys)
    }
    
    /// Applies translation updates incrementally without a full re-layout.
    func applyTranslationUpdates(newTranslations: [UUID: String], settings: ReaderSettings, theme: ReaderTheme) async {
        guard let content = bookContent else { return }
        
        let storage = settings.isPagedMode ? textStorage : unifiedTextStorage
        guard let textStorage = storage, !paragraphRanges.isEmpty else { return }
        
        let targetIDs = Set(newTranslations.keys)
        let toAdd = targetIDs.subtracting(appliedTranslations)
        let toRemove = appliedTranslations.subtracting(targetIDs)
        
        if toAdd.isEmpty && toRemove.isEmpty { return }
        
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
        
        let newRanges = await textLayoutEngine.updateParagraphs(
            in: textStorage,
            updates: updates,
            currentRanges: paragraphRanges,
            settings: settings,
            theme: theme
        )
        
        self.paragraphRanges = newRanges
        self.appliedTranslations = targetIDs
        
        if settings.isPagedMode {
            // Trigger SwiftUI update for paged mode
            self.pages = Array(self.pages)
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
             if let pageIdx = pages.firstIndex(where: { $0.startParagraphIndex <= index && $0.endParagraphIndex >= index }) {
                 currentPageIndex = pageIdx
             } else if let pageIdx = pages.firstIndex(where: { $0.startParagraphIndex >= index }) {
                 currentPageIndex = pageIdx
             } else {
                 currentPageIndex = max(0, pages.count - 1)
             }
        } else {
            scrollTarget = index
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

struct ReaderSettings {
    var fontSize: Double
    var fontDesign: ReaderFont
    var lineSpacing: Double
    var paragraphSpacing: Double
    var isPagedMode: Bool
}
