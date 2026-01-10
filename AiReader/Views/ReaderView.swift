//
//  ReaderView.swift
//  AiReader
//
//  Created by Aleksandr on 1/2/26.
//

import SwiftUI
import UIKit
import SwiftData

// MARK: - Reader View
@MainActor
struct ReaderView: View {
    let book: Book
    
    // MARK: - Environment & State
    @EnvironmentObject var bookManager: BookManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    
    // View Model
    @StateObject private var viewModel: ReaderViewModel
    
    // Translation Manager (kept here as it's a specific service state)
    @StateObject private var translationManager = TranslationManager()
    
    // MARK: - Settings (AppStorage)
    @AppStorage("readerFontSize") private var fontSize: Double = 18
    @AppStorage("readerFontDesign") private var fontDesign: ReaderFont = .serif
    @AppStorage("readerThemeName") private var themeName: String = "paper"
    // API Key is now stored in Keychain, not UserDefaults
    @State private var openRouterApiKey: String = ""
    @AppStorage("translationModel") private var translationModel: String = "xiaomi/mimo-v2-flash:free"
    @AppStorage("readerLineSpacing") private var lineSpacing: Double = 6
    @AppStorage("readerParagraphSpacing") private var paragraphSpacing: Double = 16
    @AppStorage("readerParallelMode") private var parallelMode: Bool = false
    @AppStorage("readerModePaged") private var isPagedMode: Bool = true
    
    init(book: Book) {
        self.book = book
        _viewModel = StateObject(wrappedValue: ReaderViewModel(book: book))
    }
    
    private var theme: ReaderTheme {
        ReaderTheme(rawValue: themeName) ?? .paper
    }
    
    // State for size
    @State private var viewSize: CGSize = .zero
    @State private var safeArea: UIEdgeInsets = .zero
    
    // OPTIMIZATION: Debounce task for translation updates
    @State private var translationUpdateTask: Task<Void, Never>?
    
    var body: some View {
        GeometryReader { outerGeo in
            makeMainStack(
                size: outerGeo.size,
                safeArea: UIEdgeInsets(
                    top: outerGeo.safeAreaInsets.top,
                    left: outerGeo.safeAreaInsets.leading,
                    bottom: outerGeo.safeAreaInsets.bottom,
                    right: outerGeo.safeAreaInsets.trailing
                )
            )
            .onAppear {
                self.viewSize = outerGeo.size
                let insets = outerGeo.safeAreaInsets
                self.safeArea = UIEdgeInsets(top: insets.top, left: insets.leading, bottom: insets.bottom, right: insets.trailing)
            }
            .onChange(of: outerGeo.size) { _, newSize in
                self.viewSize = newSize
                let insets = outerGeo.safeAreaInsets
                self.safeArea = UIEdgeInsets(top: insets.top, left: insets.leading, bottom: insets.bottom, right: insets.trailing)
                triggerRecalculate()
            }
        }
    }
    
    @ViewBuilder
    private func makeMainStack(size: CGSize, safeArea: UIEdgeInsets) -> some View {
        ZStack {
            // 1. Background
            theme.backgroundColor.ignoresSafeArea()
            
            // 2. Content
            contentView(size: size)
            
            // 3. Floating Interface (HUD)
            if viewModel.showControls {
                ReaderControls(
                    viewModel: viewModel,
                    translationManager: translationManager,
                    theme: theme,
                    themeName: themeName,
                    onDismiss: { dismiss() }
                )
            }
            
            // 4. Progress Bar (always visible but subtle)
            if !viewModel.showControls {
                progressIndicator
            }
        }
        .navigationBarHidden(true)
        .statusBar(hidden: !viewModel.showControls)
        // Lifecycle
        .task {
            // Load API Key from Keychain
            if let key = KeychainHelper.standard.readString(service: "ai-reader-settings", account: "openRouterApiKey") {
                self.openRouterApiKey = key
            }
            
            viewModel.setup(bookManager: bookManager)
            await viewModel.loadBook()
            
            // Configure translation
            if let content = viewModel.bookContent {
                 translationManager.configure(bookId: book.id, content: content, apiKey: openRouterApiKey, modelId: translationModel, modelContext: modelContext)
            }
            
            // Prepare unified content for both modes
            let settings = ReaderSettings(fontSize: fontSize, fontDesign: fontDesign, lineSpacing: lineSpacing, paragraphSpacing: paragraphSpacing, isPagedMode: isPagedMode)
            let translations = viewModel.showTranslationMode ? translationManager.translations : [:]
            await viewModel.prepareUnifiedContent(settings: settings, theme: theme, translations: translations)
        }
        .onChange(of: openRouterApiKey) { _, newKey in
            // Save to Keychain on change
            KeychainHelper.standard.save(newKey, service: "ai-reader-settings", account: "openRouterApiKey")
            
            if let content = viewModel.bookContent {
                translationManager.configure(bookId: book.id, content: content, apiKey: newKey, modelId: translationModel, modelContext: modelContext)
            }
        }
        .onChange(of: translationModel) { _, newModel in
            if let content = viewModel.bookContent {
                translationManager.configure(bookId: book.id, content: content, apiKey: openRouterApiKey, modelId: newModel, modelContext: modelContext)
            }
        }
        .onChange(of: viewModel.showTranslationMode) { _, isTranslation in
            if isTranslation {
                translationManager.ensureTranslation(for: viewModel.currentVisibleIndex)
            }
            // Refresh content to show/hide translations
            triggerRecalculate()
        }
        .onChange(of: translationManager.translations) { _, _ in
            // OPTIMIZATION: Debounce translation updates to avoid 20+ calls when batch completes
            if viewModel.showTranslationMode {
                translationUpdateTask?.cancel()
                translationUpdateTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 100_000_000) // 100ms debounce
                    if !Task.isCancelled {
                        updateTranslationsOnly()
                    }
                }
            }
        }
        // Recalculate on settings change
        .onChange(of: fontSize) { _, _ in triggerRecalculate() }
        .onChange(of: fontDesign) { _, _ in triggerRecalculate() }
        .onChange(of: lineSpacing) { _, _ in triggerRecalculate() }
        .onChange(of: paragraphSpacing) { _, _ in triggerRecalculate() }
        .onChange(of: isPagedMode) { _, isPaged in
             // Ensure content is ready when switching modes
            Task {
                let settings = ReaderSettings(fontSize: fontSize, fontDesign: fontDesign, lineSpacing: lineSpacing, paragraphSpacing: paragraphSpacing, isPagedMode: isPaged)
                let translations = viewModel.showTranslationMode ? translationManager.translations : [:]
                // Use geometry proxy size if available via mainStack arg, but we don't have it here easily.
                // We'll rely on view update or pass it. 
                // Actually, ReaderView body has GeometryReader 'outerGeo'. 
                // We'll trigger a recalculate which handles it
                triggerRecalculate()
            }
        }
        // Translation sync for pages
        .onChange(of: viewModel.currentPageIndex) { _, newIndex in
             if isPagedMode && viewModel.showTranslationMode {
                 translationManager.ensureTranslation(for: viewModel.currentVisibleIndex)
             }
        }
        .onDisappear {
            viewModel.onDisappear()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background || newPhase == .inactive {
                viewModel.onDisappear()
            }
        }
        .sheet(isPresented: $viewModel.showSettings) {
             AppearanceSettingsView(
                themeName: $themeName,
                fontSize: $fontSize,
                fontDesign: $fontDesign,
                lineSpacing: $lineSpacing,
                paragraphSpacing: $paragraphSpacing,
                parallelMode: $parallelMode,
                apiKey: $openRouterApiKey,
                modelId: $translationModel,
                isPagedMode: $isPagedMode,
                onClearTranslations: {
                    translationManager.clearTranslations()
                }
            )
            .presentationDetents([.fraction(0.7), .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $viewModel.showTOC) {
            if let content = viewModel.bookContent {
                ChaptersView(chapters: content.chapters, currentParagraphIndex: viewModel.currentVisibleIndex) { index in
                     viewModel.showTOC = false
                     DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                         viewModel.navigateToParagraph(index, isPagedMode: isPagedMode)
                     }
                }
            }
        }
    }
    
    private func triggerRecalculate(showLoading: Bool = true) {
        guard viewSize != .zero else { return }
        
        Task {
            let settings = ReaderSettings(fontSize: fontSize, fontDesign: fontDesign, lineSpacing: lineSpacing, paragraphSpacing: paragraphSpacing, isPagedMode: isPagedMode)
            let translations = viewModel.showTranslationMode ? translationManager.translations : [:]
            
            await viewModel.ensureContentForMode(
                settings: settings,
                theme: theme,
                translations: translations,
                size: viewSize,
                safeArea: safeArea
            )
        }
    }
    
    private func updateTranslationsOnly() {
        Task {
            let settings = ReaderSettings(fontSize: fontSize, fontDesign: fontDesign, lineSpacing: lineSpacing, paragraphSpacing: paragraphSpacing, isPagedMode: isPagedMode)
            // If mode is on, pass translations. If off (shouldn't happen here), pass empty.
            let translations = viewModel.showTranslationMode ? translationManager.translations : [:]
            await viewModel.applyTranslationUpdates(newTranslations: translations, settings: settings, theme: theme)
        }
    }
    
    // MARK: - Extracted Views
    
    @ViewBuilder
    private func contentView(size: CGSize) -> some View {
        if viewModel.isLoading {
            // Skeleton loader for better UX
            SkeletonLoaderView(theme: theme)
                .transition(.opacity)
        } else if viewModel.isPaginationCalculating {
            // Secondary skeleton with fewer lines
            SkeletonLoaderView(theme: theme, lineCount: 8)
                .transition(.opacity)
        } else {
            if isPagedMode {
                // Paged Mode (Horizontal)
                PageViewController(
                    pages: viewModel.pages,
                    currentPageIndex: $viewModel.currentPageIndex,
                    theme: theme,
                    onTap: { charIndex, paragraphId in
                        handleTap(paragraphId: paragraphId)
                    }
                )
                // Sync page changes to visible index
                .onChange(of: viewModel.currentPageIndex) { _, newIndex in
                    viewModel.onPageChanged(newIndex: newIndex)
                }
                .transition(.opacity.animation(.easeInOut(duration: 0.2)))
            } else if let textStorage = viewModel.unifiedTextStorage {
                // Scroll Mode (Vertical)
                UnifiedReaderTextView(
                    attributedText: textStorage as NSAttributedString,
                    theme: theme,
                    contentInsets: ReaderTheme.defaultContentInsets,
                    currentParagraphIndex: viewModel.currentVisibleIndex,
                    paragraphRanges: viewModel.paragraphRanges,
                    onScrollPositionChanged: { index in
                        viewModel.onScrollPositionChanged(newIndex: index)
                        if viewModel.showTranslationMode {
                            translationManager.ensureTranslation(for: index)
                        }
                    },
                    onTap: { charIndex, paragraphId in
                        handleTap(paragraphId: paragraphId)
                    }
                )
                .transition(.opacity.animation(.easeInOut(duration: 0.2)))
            } else {
                Text("Ошибка загрузки")
                    .foregroundColor(theme.textColor)
            }
        }
    }
    
    // Tap Handler shared between modes
    private func handleTap(paragraphId: UUID?) {
        // Toggle Controls on tap
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
            viewModel.showControls.toggle()
        }
        
        // Handle Translation
        if let pid = paragraphId, let pIndex = viewModel.paragraphIndexMap[pid] {
            viewModel.currentVisibleIndex = pIndex
            if viewModel.showTranslationMode {
                translationManager.ensureTranslation(for: pIndex)
            }
        }
    }
    
    // MARK: - Page Estimation Helpers
    
    private func estimatedPageCount(size: CGSize) -> Int {
        guard let storage = viewModel.unifiedTextStorage, storage.length > 0 else { return 1 }
        // Rough estimate: chars per page based on size
        let charsPerPage = Int((size.width - 40) * (size.height - 80) / 200) // Approximate
        return max(1, storage.length / max(1, charsPerPage))
    }
    
    private func estimatedCharOffset(forPage page: Int, size: CGSize) -> Int {
        guard let storage = viewModel.unifiedTextStorage else { return 0 }
        let charsPerPage = Int((size.width - 40) * (size.height - 80) / 200)
        return min(page * charsPerPage, storage.length - 1)
    }
    
    private func findParagraphIndex(forCharOffset offset: Int) -> Int? {
        for (index, range) in viewModel.paragraphRanges.enumerated() {
            if NSLocationInRange(offset, range) {
                return index
            }
        }
        return nil
    }
    
    private var progressIndicator: some View {
        let total = viewModel.bookContent?.paragraphs.count ?? 1
        let progress = total > 0 ? Double(viewModel.currentVisibleIndex) / Double(total) : 0

        return VStack {
            Spacer()
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(theme.textColor.opacity(0.08))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [theme.tintColor.opacity(0.8), theme.tintColor],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: geo.size.width * CGFloat(progress))
                        .animation(.easeOut(duration: 0.3), value: progress)
                }
            }
            .frame(height: 3)
            .padding(.horizontal, ReaderTheme.horizontalPadding)
            .padding(.bottom, 10)
            .opacity(0.7)
        }
    }
}
