//
//  ReaderViewModel.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import SwiftUI
import Combine

@MainActor
class ReaderViewModel: ObservableObject {
    // MARK: - Dependencies
    let book: Book
    private var bookManager: BookManager?
    private let textLayoutEngine = TextLayoutEngine()
    
    // MARK: - Published State
    
    // Content
    @Published var bookContent: BookContent?
    @Published var isLoading = true
    @Published var pages: [RenderPage] = [] // Updated to RenderPage
    @Published var isPaginationCalculating = false
    @Published var paginationStatusMessage: String = ""
    
    // V2: Unified Reader State
    @Published var unifiedTextStorage: NSTextStorage?
    @Published var paragraphRanges: [NSRange] = []
    var paragraphIndexMap: [UUID: Int] = [:]
    
    // Internal generic storage to keep reference
    private var textStorage: NSTextStorage?
    private var appliedTranslations: Set<UUID> = [] // Tracks currently applied translations

    
    // Reading Progress
    @Published var currentVisibleIndex: Int = 0 // Paragraph Index
    @Published var currentPageIndex: Int = 0
    @Published var scrollTarget: Int?
    
    // UI State
    @Published var showControls = true
    @Published var showSettings = false
    @Published var showTOC = false
    @Published var showTranslationMode = false
    
    // MARK: - Init
    init(book: Book) {
        self.book = book
    }
    
    func setup(bookManager: BookManager) {
        self.bookManager = bookManager
    }
    
    // MARK: - Loading
    
    func loadBook() async {
        guard let bookManager = bookManager else { return }
        isLoading = true
        // Offload to background task to prevent UI freeze
        let content = await bookManager.loadContent(for: book)
        
        if let content {
            self.bookContent = content
            self.restorePosition()
            
            // If total paragraphs wasn't set correctly before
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
    
    // MARK: - Pagination
    
    func rePaginate(size: CGSize, safeArea: UIEdgeInsets, settings: ReaderSettings, theme: ReaderTheme, translations: [UUID: String] = [:]) {
        guard settings.isPagedMode else { return }
        
        Task { [weak self] in
            guard let self = self else { return }
            
            // Calculate relative progress
            let total = self.bookContent?.paragraphs.count ?? 1
            let safeTotal = total > 0 ? total : 1
            // Use currentVisibleIndex as the source of truth for location
            let targetPara = self.currentVisibleIndex
            
            await self.calculatePages(size: size, safeArea: safeArea, settings: settings, theme: theme, translations: translations)
            
            // Restore position to the exact paragraph we were at
            if !self.pages.isEmpty {
                self.navigateToParagraph(targetPara, isPagedMode: true)
            }
        }
    }
    
    // Ensure content is ready for the target mode
    // forceRebuild: Set to true when translation mode toggles to reapply translations
    func ensureContentForMode(settings: ReaderSettings, theme: ReaderTheme, translations: [UUID: String], size: CGSize, safeArea: UIEdgeInsets, forceRebuild: Bool = false) async {
        if settings.isPagedMode {
            // Need pages - rebuild if forced OR if empty/nil
            if forceRebuild || pages.isEmpty || textStorage == nil {
                await calculatePages(size: size, safeArea: safeArea, settings: settings, theme: theme, translations: translations)
            }
            // Ensure we are at the right page for current visible index
            restorePageIndex()
        } else {
            // Need unified storage - rebuild if forced OR if nil
            if forceRebuild || unifiedTextStorage == nil {
                await prepareUnifiedContent(settings: settings, theme: theme, translations: translations)
            }
            // Scroll target should be set by view when it appears, but we can hint it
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
        
        // Sync page index
        restorePageIndex()
    }
    
    // MARK: - V2 Unified Reader Preparation
    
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
        
        // Sync state
        self.appliedTranslations = Set(translations.keys)
    }
    
    /// Applies translation updates incrementally - works for BOTH paged and scroll modes.
    /// This avoids expensive full re-layout when only translations change.
    func applyTranslationUpdates(newTranslations: [UUID: String], settings: ReaderSettings, theme: ReaderTheme) async {
        guard let content = bookContent else { return }
        
        // Determine which storage to update
        let storage: NSTextStorage?
        if settings.isPagedMode {
            storage = textStorage
        } else {
            storage = unifiedTextStorage
        }
        
        guard let textStorage = storage else { return }
        guard !paragraphRanges.isEmpty else { 
            print("ReaderViewModel: No paragraphRanges available for incremental update")
            return 
        }
        
        let targetIDs = Set(newTranslations.keys)
        let toAdd = targetIDs.subtracting(appliedTranslations)
        let toRemove = appliedTranslations.subtracting(targetIDs)
        
        if toAdd.isEmpty && toRemove.isEmpty { return }
        
        print("ReaderViewModel: Applying \(toAdd.count) translations, reverting \(toRemove.count)")
        
        var updates: [(Int, Paragraph, ParagraphUpdateAction)] = []
        
        // Handle additions
        for id in toAdd {
            if let index = paragraphIndexMap[id], index < content.paragraphs.count {
                let para = content.paragraphs[index]
                if let text = newTranslations[id] {
                    updates.append((index, para, .translate(text)))
                }
            }
        }
        
        // Handle removals
        for id in toRemove {
            if let index = paragraphIndexMap[id], index < content.paragraphs.count {
                let para = content.paragraphs[index]
                updates.append((index, para, .revert))
            }
        }
        
        guard !updates.isEmpty else { return }
        
        // Apply updates (this modifies the shared textStorage in-place)
        let newRanges = await textLayoutEngine.updateParagraphs(
            in: textStorage,
            updates: updates,
            currentRanges: paragraphRanges,
            settings: settings,
            theme: theme
        )
        
        self.paragraphRanges = newRanges
        self.appliedTranslations = targetIDs
        
        // Force UI refresh for paged mode by updating pages array reference
        if settings.isPagedMode {
            // Create new page array with same content to trigger SwiftUI update
            self.pages = Array(self.pages)
        }
    }
    
    private func restorePageIndex() {
        if let idx = pages.firstIndex(where: { $0.startParagraphIndex <= currentVisibleIndex && $0.endParagraphIndex >= currentVisibleIndex }) {
            currentPageIndex = idx
        } else {
            // Fallback: try to find start index >=
            if let idx = pages.firstIndex(where: { $0.startParagraphIndex >= currentVisibleIndex }) {
                currentPageIndex = idx
            } else {
                currentPageIndex = max(0, pages.count - 1)
            }
        }
    }
    
    // MARK: - Navigation
    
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

// Helper struct to pass settings easily
struct ReaderSettings {
    var fontSize: Double
    var fontDesign: ReaderFont
    var lineSpacing: Double
    var paragraphSpacing: Double
    var isPagedMode: Bool
}
