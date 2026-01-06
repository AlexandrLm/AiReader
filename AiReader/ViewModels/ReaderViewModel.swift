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
    private let paginationService = PaginationService()
    
    // MARK: - Published State
    
    // Content
    @Published var bookContent: BookContent?
    @Published var isLoading = true
    @Published var pages: [Page] = []
    @Published var isPaginationCalculating = false
    
    // Reading Progress
    @Published var currentVisibleIndex: Int = 0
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
        let content = await Task.detached(priority: .userInitiated) { [bookManager, book] in
            return await bookManager.loadContent(for: book)
        }.value
        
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
    
    func rePaginate(size: CGSize, settings: ReaderSettings) {
        guard settings.isPagedMode else { return }
        
        Task {
            // Calculate relative progress
            let total = bookContent?.paragraphs.count ?? 1
            let safeTotal = total > 0 ? total : 1
            let oldProgress = Double(currentVisibleIndex) / Double(safeTotal)
            
            await calculatePages(size: size, settings: settings)
            
            // Restore position
            if !pages.isEmpty {
                let targetPara = Int(Double(safeTotal) * oldProgress)
                navigateToParagraph(targetPara, isPagedMode: true)
            }
        }
    }
    
    func calculatePages(size: CGSize, settings: ReaderSettings) async {
        guard let content = bookContent else { return }
        
        isPaginationCalculating = true
        
        let newPages = await paginationService.paginate(
            content: content,
            bookId: book.id,
            size: size,
            fontSize: settings.fontSize,
            fontDesign: settings.fontDesign,
            lineSpacing: settings.lineSpacing,
            paragraphSpacing: settings.paragraphSpacing
        )
        
        self.pages = newPages
        self.isPaginationCalculating = false
        
        // Sync page index
        restorePageIndex()
    }
    
    private func restorePageIndex() {
        if let idx = pages.firstIndex(where: { $0.startParagraphIndex <= currentVisibleIndex && $0.endParagraphIndex >= currentVisibleIndex }) {
            currentPageIndex = idx
        } else {
            currentPageIndex = 0
        }
    }
    
    // MARK: - Navigation
    
    func navigateToParagraph(_ index: Int, isPagedMode: Bool) {
        currentVisibleIndex = index
        saveProgress(index)
        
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
            saveProgress(page.startParagraphIndex)
        }
    }
    
    func onScrollPositionChanged(newIndex: Int) {
        currentVisibleIndex = newIndex
        saveProgress(newIndex)
    }
    
    private func saveProgress(_ index: Int) {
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
