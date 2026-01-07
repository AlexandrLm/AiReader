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
            
            // Initial Pagination
            if isPagedMode {
                let settings = ReaderSettings(fontSize: fontSize, fontDesign: fontDesign, lineSpacing: lineSpacing, paragraphSpacing: paragraphSpacing, isPagedMode: isPagedMode)
                await viewModel.calculatePages(size: size, safeArea: safeArea, settings: settings, theme: theme)
            }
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
        }
        // Recalculate pages on settings change
        .onChange(of: fontSize) { _, _ in triggerRepaginate(size: size, safeArea: safeArea) }
        .onChange(of: fontDesign) { _, _ in triggerRepaginate(size: size, safeArea: safeArea) }
        .onChange(of: lineSpacing) { _, _ in triggerRepaginate(size: size, safeArea: safeArea) }
        .onChange(of: paragraphSpacing) { _, _ in triggerRepaginate(size: size, safeArea: safeArea) }
        .onChange(of: isPagedMode) { _, newMode in
            if newMode {
                triggerRepaginate(size: size, safeArea: safeArea)
            } else {
                // Switch to scroll: sync position
                 if !viewModel.pages.isEmpty && viewModel.currentPageIndex < viewModel.pages.count {
                     let target = viewModel.pages[viewModel.currentPageIndex].startParagraphIndex
                     viewModel.scrollTarget = target
                     viewModel.currentVisibleIndex = target
                 }
            }
        }
        // Translation sync for pages
        .onChange(of: viewModel.currentPageIndex) { _, newIndex in
             if isPagedMode && viewModel.showTranslationMode {
                 if !viewModel.pages.isEmpty && newIndex < viewModel.pages.count {
                     let idx = viewModel.pages[newIndex].startParagraphIndex
                     translationManager.ensureTranslation(for: idx)
                 }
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
    
    private func triggerRepaginate(size: CGSize, safeArea: UIEdgeInsets) {
        let settings = ReaderSettings(fontSize: fontSize, fontDesign: fontDesign, lineSpacing: lineSpacing, paragraphSpacing: paragraphSpacing, isPagedMode: isPagedMode)
        viewModel.rePaginate(size: size, safeArea: safeArea, settings: settings, theme: theme)
    }
    
    // MARK: - Extracted Views
    
    @ViewBuilder
    private func contentView(size: CGSize) -> some View {
        if viewModel.isLoading {
            ProgressView("Загрузка книги...")
                .tint(theme.textColor)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let content = viewModel.bookContent {
            Group {
                if isPagedMode {
                    if viewModel.isPaginationCalculating {
                         ProgressView("Верстка страниц...")
                            .tint(theme.textColor)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if viewModel.pages.isEmpty {
                         Text("Ошибка верстки")
                    } else {
                        // Page View Mode
                        PageViewController(
                            pages: viewModel.pages,
                            currentPageIndex: $viewModel.currentPageIndex,
                            theme: theme,
                            onTap: { index, paragraphId in
                                // Toggle Controls on tap by default
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    viewModel.showControls.toggle()
                                }
                                
                                // Handle Translation
                                if let pid = paragraphId, let content = viewModel.bookContent {
                                    if let pIndex = content.paragraphs.firstIndex(where: { $0.id == pid }) {
                                        // If we want to show translation mode
                                        viewModel.currentVisibleIndex = pIndex
                                        if viewModel.showTranslationMode {
                                            translationManager.ensureTranslation(for: pIndex)
                                        } else {
                                            // Maybe just ensure translation is loaded and show a popup?
                                            // For now, let's just ensure it syncs access
                                        }
                                    }
                                }
                            }
                        )
                        // Sync back to ViewModel
                        .onChange(of: viewModel.currentPageIndex) { _, newIndex in
                            viewModel.onPageChanged(newIndex: newIndex)
                        }
                    }
                } else {
                    // Scroll Mode
                    scrollViewMode(content: content, size: size)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                viewModel.showControls.toggle()
                            }
                        }
                }
            }
        }
    }
    
    private func scrollViewMode(content: BookContent, size: CGSize) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(content.paragraphs.enumerated()), id: \.offset) { index, paragraph in
                        let translation = viewModel.showTranslationMode ? translationManager.translations[paragraph.id] : nil
                        
                        ScrollParagraphView(
                            paragraph: paragraph,
                            theme: theme,
                            fontSize: fontSize,
                            fontDesign: fontDesign,
                            lineSpacing: lineSpacing,
                            paragraphSpacing: paragraphSpacing,
                            translatedText: translation,
                            isLoadingTranslation: viewModel.showTranslationMode && translation == nil && translationManager.isTranslating,
                            showTranslationMode: viewModel.showTranslationMode,
                            parallelMode: parallelMode,
                            width: size.width - 40,
                            translationManager: translationManager
                        )
                        .id(index)
                        .onAppear {
                            viewModel.onScrollPositionChanged(newIndex: index)
                            // Don't save on every scroll frame, ViewModel has debounce logic if needed, 
                            // but currently onPageChanged/Update calls save. 
                            // We can call viewModel.navigateToParagraph(index, isPagedMode: false) but that triggers recursion if it sets scrollTarget
                            // Just update index locally and triggering translation is enough
                            
                            if viewModel.showTranslationMode {
                                translationManager.ensureTranslation(for: index)
                            }
                        }
                    }
                }
                .padding(.vertical, 80)
            }
            .onAppear {
                if viewModel.currentVisibleIndex > 0 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        proxy.scrollTo(viewModel.currentVisibleIndex, anchor: .top)
                    }
                }
            }
            .onChange(of: viewModel.scrollTarget) { _, target in
                if let target = target {
                    withAnimation {
                         proxy.scrollTo(target, anchor: .top)
                    }
                    viewModel.scrollTarget = nil
                }
            }
        }
    }
    
    private var progressIndicator: some View {
        let progress = isPagedMode 
            ? (viewModel.pages.isEmpty ? 0 : Double(viewModel.currentPageIndex) / Double(viewModel.pages.count))
            : (book.totalParagraphs > 0 ? Double(viewModel.currentVisibleIndex) / Double(book.totalParagraphs) : 0)

        return VStack {
            Spacer()
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(theme.textColor.opacity(0.1))
                    Capsule()
                        .fill(Color.blue)
                        .frame(width: geo.size.width * CGFloat(progress))
                }
            }
            .frame(height: 4)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            .opacity(0.6)
        }
    }
}
