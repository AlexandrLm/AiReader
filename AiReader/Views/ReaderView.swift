import SwiftUI
import UIKit
import SwiftData
import os

@MainActor
struct ReaderView: View {
    
    // MARK: - Properties
    
    let book: Book
    
    @EnvironmentObject var bookManager: BookManager
    @EnvironmentObject var subscriptionManager: RevenueCatSubscriptionManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    
    @StateObject private var viewModel: ReaderViewModel
    @StateObject private var translationManager = TranslationManager()
    @EnvironmentObject var energyManager: TranslationEnergyManager
    @StateObject private var adManager = RewardedAdManager.shared
    
    // MARK: - User Settings (AppStorage)
    
    @AppStorage(AppConfiguration.UserDefaultsKeys.fontSize) private var fontSize: Double = 18
    @AppStorage(AppConfiguration.UserDefaultsKeys.fontDesign) private var fontDesign: ReaderFont = .newYork
    @AppStorage(AppConfiguration.UserDefaultsKeys.themeName) private var themeName: String = "paper"
    @AppStorage(AppConfiguration.UserDefaultsKeys.lineSpacing) private var lineSpacing: Double = 6
    @AppStorage(AppConfiguration.UserDefaultsKeys.paragraphSpacing) private var paragraphSpacing: Double = 16
    @AppStorage(AppConfiguration.UserDefaultsKeys.parallelMode) private var parallelMode: Bool = false
    @AppStorage(AppConfiguration.UserDefaultsKeys.isPagedMode) private var isPagedMode: Bool = false

    
    // MARK: - View State
    
    @State private var viewSize: CGSize = .zero
    @State private var safeArea: UIEdgeInsets = .zero
    @State private var contentOpacity: Double = 1.0
    @State private var showSearch = false
    
    // MARK: - Selection Translation State
    
    @State private var selectedTextOriginal: String = ""
    @State private var selectedTextTranslation: String = ""
    @State private var showTranslationResult = false
    @State private var isTranslatingSelection = false
    @State private var showOutOfEnergyOverlay = false
    
    // MARK: - Glossary State
    @State private var showGlossaryAddAlert = false
    @State private var glossaryTermToAdd: String = ""
    @State private var glossaryTranslationInput: String = ""
    
    // MARK: - Quote Card State
    @State private var showQuotePreview = false
    @State private var selectedQuoteText: String = ""
    
    // MARK: - Footnote State
    @State private var showFootnotePopup = false
    @State private var selectedFootnoteText: String = ""
    
    // MARK: - Annotation State
    @State private var showAnnotationNoteEditor = false
    @State private var annotationSelectedText: String = ""
    @State private var annotationParagraphId: UUID?
    @State private var annotationRangeLocation: Int = 0
    @State private var annotationRangeLength: Int = 0
    @State private var annotationSelectedColor: AnnotationColor = .yellow
    
    // MARK: - Debounce Tasks
    
    @State private var translationUpdateTask: Task<Void, Never>?
    @State private var settingsUpdateTask: Task<Void, Never>?
    
    // MARK: - Computed Properties
    
    private var theme: ReaderTheme {
        ReaderTheme(rawValue: themeName) ?? .paper
    }
    
    
    private var currentTranslations: [UUID: String] {
        translationManager.displayMode != .off ? translationManager.translations : [:]
    }
    
    // MARK: - Init
    
    init(book: Book) {
        self.book = book
        _viewModel = StateObject(wrappedValue: ReaderViewModel(book: book))
    }
    
    // MARK: - Body
    
    var body: some View {
        GeometryReader { geo in
            mainContent(geometry: geo)
        }
    }
    
    @ViewBuilder
    private func mainContent(geometry geo: GeometryProxy) -> some View {
        let insets = UIEdgeInsets(
            top: geo.safeAreaInsets.top,
            left: geo.safeAreaInsets.leading,
            bottom: geo.safeAreaInsets.bottom,
            right: geo.safeAreaInsets.trailing
        )
        
        makeMainStack(size: geo.size, safeArea: insets)
            .onAppear { updateGeometry(size: geo.size, insets: geo.safeAreaInsets) }
            .onChange(of: geo.size) { _, newSize in
                updateGeometry(size: newSize, insets: geo.safeAreaInsets)
                triggerRecalculate()
            }
    }
    
    private func updateGeometry(size: CGSize, insets: EdgeInsets) {
        viewSize = size
        safeArea = UIEdgeInsets(
            top: insets.top,
            left: insets.leading,
            bottom: insets.bottom,
            right: insets.trailing
        )
    }
    
    @ViewBuilder
    private func makeMainStack(size: CGSize, safeArea: UIEdgeInsets) -> some View {
        mainZStack(size: size)
            .navigationBarHidden(true)
            .statusBar(hidden: !viewModel.showControls)
            .task(id: book.id) { await performInitialLoad() }
            .modifier(ReaderEventModifiers(
                viewModel: viewModel,
                translationManager: translationManager,
                isPagedMode: isPagedMode,
                fontSize: fontSize,
                fontDesign: fontDesign,
                lineSpacing: lineSpacing,
                paragraphSpacing: paragraphSpacing,
                themeName: themeName,
                scenePhase: scenePhase,
                viewSize: viewSize,
                onDebouncedUpdate: debouncedSettingsUpdate, // Assuming this method exists in ReaderView
                onTriggerRecalculate: triggerRecalculate,
                onUpdateTranslations: updateTranslationsOnly,
                onModeChange: handleModeChange,
                onCheckMilestones: checkMilestones
            ))
            .modifier(ReaderSheetModifiers(
                viewModel: viewModel,
                translationManager: translationManager,
                themeName: $themeName,
                fontSize: $fontSize,
                fontDesign: $fontDesign,
                lineSpacing: $lineSpacing,
                paragraphSpacing: $paragraphSpacing,
                isPagedMode: $isPagedMode
            ))
    }
    
    @ViewBuilder
    private func mainZStack(size: CGSize) -> some View {
        ZStack {
            theme.backgroundColor.ignoresSafeArea()
            
            contentView(size: size)
                .opacity(contentOpacity)
            
                
                ReaderControls(
                    viewModel: viewModel,
                    translationManager: translationManager,
                    theme: theme,
                    themeName: themeName,
                    isPagedMode: isPagedMode,
                    onDismiss: { dismiss() },
                    onShowSearch: { showSearch = true }
                )
            
            if !viewModel.showControls {
                progressIndicator
            }
        }
        .modifier(ReaderOverlayModifiers(
            viewModel: viewModel,
            translationManager: translationManager,
            book: book,
            showSearch: $showSearch,
            selectedTextOriginal: $selectedTextOriginal,
            selectedTextTranslation: $selectedTextTranslation,
            showTranslationResult: $showTranslationResult,
            isTranslatingSelection: $isTranslatingSelection,
            showOutOfEnergyOverlay: $showOutOfEnergyOverlay,
            showFootnotePopup: $showFootnotePopup,
            selectedFootnoteText: $selectedFootnoteText,
            showGlossaryAddAlert: $showGlossaryAddAlert,
            glossaryTermToAdd: $glossaryTermToAdd,
            glossaryTranslationInput: $glossaryTranslationInput,
            showQuotePreview: $showQuotePreview,
            selectedQuoteText: $selectedQuoteText,
            theme: theme,
            showRewardedAd: showRewardedAd
        ))
        .sheet(isPresented: $showAnnotationNoteEditor) {
            if let pId = annotationParagraphId {
                AnnotationNoteEditor(
                    selectedText: annotationSelectedText,
                    bookId: book.id,
                    paragraphId: pId,
                    rangeLocation: annotationRangeLocation,
                    rangeLength: annotationRangeLength,
                    onSaved: {
                        viewModel.loadAnnotations()
                        viewModel.refreshAnnotationForParagraph(
                            pId,
                            theme: theme,
                            displayMode: translationManager.displayMode,
                            glossary: translationManager.bookGlossary,
                            currentTranslations: currentTranslations
                        )
                    }
                )
            }
        }
        .sheet(isPresented: $viewModel.showAnnotationsList) {
            AnnotationsListView(
                bookId: book.id,
                bookTitle: book.title,
                bookAuthor: book.author,
                chapters: viewModel.bookContent?.chapters ?? [],
                paragraphIndexMap: viewModel.paragraphIndexMap,
                theme: theme,
                onNavigateToParagraph: { paragraphId in
                    if let idx = viewModel.paragraphIndexMap[paragraphId] {
                        viewModel.navigateToParagraph(idx, isPagedMode: isPagedMode)
                    }
                },
                onDismiss: { viewModel.showAnnotationsList = false }
            )
        }
    }
    
    private func performInitialLoad() async {
        viewModel.setup(bookManager: bookManager)
        viewModel.setupAnnotationService(modelContainer: modelContext.container)
        await viewModel.loadBook()
        viewModel.loadAnnotations()
        
        if let content = viewModel.bookContent {
            translationManager.configure(book: book, content: content, modelContext: modelContext)
        }
        
        // Use ensureContentForMode to handle both paged and scroll modes properly.
        // Previously called prepareUnifiedContent which only set up scroll mode,
        // leaving paged mode with empty pages.
        guard viewSize != .zero else {
            // Geometry not yet available — prepareUnifiedContent as fallback,
            // triggerRecalculate will fire once geometry updates.
            await viewModel.prepareUnifiedContent(theme: theme, translations: currentTranslations, displayMode: translationManager.displayMode, glossary: translationManager.bookGlossary)
            return
        }
        
        await viewModel.ensureContentForMode(
            theme: theme,
            translations: currentTranslations,
            displayMode: translationManager.displayMode,
            size: viewSize,
            safeArea: safeArea,
            forceRebuild: true,
            glossary: translationManager.bookGlossary
        )
    }
    
    private func handleModeChange() {
        Task { @MainActor in
            withAnimation(.easeOut(duration: 0.15)) {
                contentOpacity = 0
            }
            
            do {
                try await Task.sleep(nanoseconds: 150_000_000)
            } catch {
                Log.error("Sleep interrupted: \(error.localizedDescription)")
            }
            triggerRecalculate(forceRebuild: true)
            do {
                try await Task.sleep(nanoseconds: 100_000_000)
            } catch {
                Log.error("Sleep interrupted: \(error.localizedDescription)")
            }
            
            withAnimation(.easeIn(duration: 0.2)) {
                contentOpacity = 1
            }
            Haptics.soft()
        }
    }
}

// MARK: - View Modifiers

@MainActor
private struct ReaderEventModifiers: ViewModifier {
    @ObservedObject var viewModel: ReaderViewModel
    @ObservedObject var translationManager: TranslationManager
    @EnvironmentObject var subscriptionManager: RevenueCatSubscriptionManager
    @EnvironmentObject var energyManager: TranslationEnergyManager
    let isPagedMode: Bool
    let fontSize: Double
    let fontDesign: ReaderFont
    let lineSpacing: Double
    let paragraphSpacing: Double
    let themeName: String
    let scenePhase: ScenePhase
    let viewSize: CGSize
    let onDebouncedUpdate: () -> Void
    let onTriggerRecalculate: (Bool, Bool) -> Void
    let onUpdateTranslations: () -> Void
    let onModeChange: () -> Void
    let onCheckMilestones: (Int) -> Void
    
    @State private var translationUpdateTask: Task<Void, Never>?
    
    func body(content: Content) -> some View {
        registerObservers(to: content)
    }
    
    @ViewBuilder
    private func registerObservers(to content: Content) -> some View {
        content
            .onChange(of: translationManager.displayMode) { _, newMode in
                handleTranslationModeChange(newMode)
            }
            .onChange(of: translationManager.translations) { _, _ in
                handleTranslationsChange()
            }
            .onChange(of: translationManager.bookGlossary) { _, _ in
                handleTranslationsChange()
            }
            .onChange(of: fontSize) { _, _ in onDebouncedUpdate() }
            .onChange(of: fontDesign) { _, _ in onDebouncedUpdate() }
            .onChange(of: lineSpacing) { _, _ in onDebouncedUpdate() }
            .onChange(of: paragraphSpacing) { _, _ in onDebouncedUpdate() }
            .onChange(of: themeName) { _, _ in onDebouncedUpdate() }
            .onChange(of: isPagedMode) { _, _ in onModeChange() }
            .onChange(of: viewModel.currentPageIndex) { _, newIndex in
                handlePageIndexChange(newIndex)
            }
            .onDisappear { viewModel.onDisappear() }
            .onChange(of: scenePhase) { oldPhase, newPhase in
                handleScenePhaseChange(oldPhase: oldPhase, newPhase: newPhase)
            }
            .onChange(of: translationManager.showAccessRequired) { _, isRequired in
                handleAccessRequiredChange(isRequired)
            }
    }
    
    private func handlePageIndexChange(_ newIndex: Int) {
        if isPagedMode && translationManager.displayMode != .off {
            translationManager.ensureTranslation(for: viewModel.currentVisibleIndex)
        }
        onCheckMilestones(newIndex)
    }
    
    private func handleAccessRequiredChange(_ isRequired: Bool) {
        guard isRequired, translationManager.displayMode != .off else { return }
        withAnimation { translationManager.displayMode = .off }
    }
    
    private func handleTranslationModeChange(_ mode: TranslationDisplayMode) {
        if mode != .off {
            // Pro users bypass all restrictions
            if !subscriptionManager.isPro {
                // Free users need energy
                if energyManager.isOutOfEnergy {
                    // Will be handled by overlay in ReaderView
                    return
                }
            }
            translationManager.ensureTranslation(for: viewModel.currentVisibleIndex)
        }
        onTriggerRecalculate(true, true)
    }
    
    private func handleTranslationsChange() {
        // Remove the guard check for displayMode != .off because glossary 
        // should be visible even if global translation is off.
        translationUpdateTask?.cancel()
        translationUpdateTask = Task { @MainActor in
            // P0 FIX: Increased debounce 100ms → 300ms to reduce layout thrashing
            do {
                try await Task.sleep(nanoseconds: 300_000_000)
            } catch {
                // Expected when task is cancelled
            }
            if !Task.isCancelled {
                onUpdateTranslations()
            }
        }
    }
    
    private func handleScenePhaseChange(oldPhase: ScenePhase, newPhase: ScenePhase) {
        if newPhase == .background || newPhase == .inactive {
            viewModel.onDisappear()
        } else if newPhase == .active && oldPhase != .active {
            if !viewModel.isLoading && viewSize != .zero {
                onTriggerRecalculate(false, false)
            }
        }
    }
}

@MainActor
private struct ReaderSheetModifiers: ViewModifier {
    @ObservedObject var viewModel: ReaderViewModel
    @ObservedObject var translationManager: TranslationManager
    @EnvironmentObject var subscriptionManager: RevenueCatSubscriptionManager
    @EnvironmentObject var energyManager: TranslationEnergyManager
    @Binding var themeName: String
    @Binding var fontSize: Double
    @Binding var fontDesign: ReaderFont
    @Binding var lineSpacing: Double
    @Binding var paragraphSpacing: Double
    @Binding var isPagedMode: Bool
    
    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $viewModel.showSettings) {
                AppearanceSettingsView(
                    themeName: $themeName,
                    fontSize: $fontSize,
                    fontDesign: $fontDesign,
                    lineSpacing: $lineSpacing,
                    paragraphSpacing: $paragraphSpacing,
                    isPagedMode: $isPagedMode,
                    translationManager: translationManager
                )
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
            }
            .sheet(isPresented: $viewModel.showTOC) {
                tocSheet
            }
            .sheet(isPresented: $translationManager.showAccessRequired) {
                RevenueCatPaywallView()
            }
            .sheet(isPresented: $viewModel.showGlossary, onDismiss: {
                translationManager.loadGlossary(bookId: viewModel.book.id)
            }) {
                GlossaryListView(
                    bookId: viewModel.book.id, 
                    theme: ReaderTheme(rawValue: themeName) ?? .paper
                )
            }
    }
    
    @ViewBuilder
    private var tocSheet: some View {
        if let content = viewModel.bookContent {
            ChaptersView(
                chapters: content.chapters,
                currentParagraphIndex: viewModel.currentVisibleIndex,
                totalParagraphs: content.paragraphs.count,
                translationProgress: translationManager.chapterTranslationProgress,
                theme: ReaderTheme(rawValue: themeName) ?? .paper,
                onSelect: { chapterIndex, paragraphIndex in
                    viewModel.showTOC = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        viewModel.navigateToChapter(chapterIndex, paragraphIndex: paragraphIndex, isPagedMode: isPagedMode)
                    }
                }
            )
        }
    }
}

// MARK: - ReaderView Extension

extension ReaderView {
    
    
    // MARK: - Content Recalculation
    
    private func triggerRecalculate(showLoading: Bool = true, forceRebuild: Bool = false) {
        guard viewSize != .zero else { return }
        
        Task {
            await viewModel.ensureContentForMode(
                theme: theme,
                translations: currentTranslations,
                displayMode: translationManager.displayMode,
                size: viewSize,
                safeArea: safeArea,
                forceRebuild: forceRebuild,
                glossary: translationManager.bookGlossary
            )
        }
    }
    
    private func updateTranslationsOnly() {
        Task {
            await viewModel.applyTranslationUpdates(
                newTranslations: currentTranslations,
                theme: theme,
                displayMode: translationManager.displayMode,
                glossary: translationManager.bookGlossary
            )
        }
    }
    
    private func debouncedSettingsUpdate() {
        settingsUpdateTask?.cancel()
        settingsUpdateTask = Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: 300_000_000)
            } catch {
                // Expected when task is cancelled
            }
            guard !Task.isCancelled else { return }
            triggerRecalculate(forceRebuild: true)
        }
    }
    
    // MARK: - Content View
    
    @ViewBuilder
    private func contentView(size: CGSize) -> some View {
        if viewModel.isLoading {
            SkeletonLoaderView(theme: theme, statusMessage: "Загрузка книги...")
                .transition(.opacity)
        } else if viewModel.isPaginationCalculating {
            SkeletonLoaderView(
                theme: theme,
                lineCount: 8,
                statusMessage: viewModel.paginationStatusMessage
            )
            .transition(.opacity)
        } else {
            readerContent
        }
    }
    
    @ViewBuilder
    private var readerContent: some View {
        if isPagedMode {
            pagedContent
        } else if let textStorage = viewModel.unifiedTextStorage {
            scrollContent(textStorage: textStorage)
        } else {
            Text("Ошибка загрузки")
                .foregroundColor(theme.textColor)
        }
    }
    
    private var pagedContent: some View {
        PageViewController(
            pages: viewModel.pages,
            sharedTextStorage: viewModel.pagedTextStorage,
            currentPageIndex: $viewModel.currentPageIndex,
            updateVersion: viewModel.updateVersion,
            theme: theme,
            onTap: { _, paragraphId in handleTap(paragraphId: paragraphId) },
            onTapFootnote: handleFootnoteTap,
            onAddToGlossary: handleAddToGlossary,
            onTranslateSelection: handleTranslateSelection,
            onShareQuote: handleShareQuote,
            onHighlightSelection: handleHighlightSelection,
            onAddNote: handleAddNote,
            onHoldParagraph: handleHoldParagraph,
            onReleaseParagraph: handleReleaseParagraph
        )
        .onChange(of: viewModel.currentPageIndex) { _, newIndex in
            viewModel.onPageChanged(newIndex: newIndex)
            checkMilestones(newIndex: newIndex)
        }
        .transition(.opacity.animation(.easeInOut(duration: 0.2)))
    }
    
    private func scrollContent(textStorage: NSTextStorage) -> some View {
        UnifiedReaderTextView(
            attributedText: textStorage as NSAttributedString,
            theme: theme,
            contentInsets: ReaderTheme.defaultContentInsets,
            currentParagraphIndex: viewModel.currentVisibleIndex,
            paragraphRanges: viewModel.paragraphRanges,
            updateVersion: viewModel.updateVersion,
            onScrollPositionChanged: handleScrollChange,
            navigationTarget: viewModel.scrollTarget,
            onTap: { _, paragraphId in handleTap(paragraphId: paragraphId) },
            onTapFootnote: handleFootnoteTap,
            onAddToGlossary: handleAddToGlossary,
            onTranslateSelection: handleTranslateSelection,
            onShareQuote: handleShareQuote,
            onHighlightSelection: handleHighlightSelection,
            onAddNote: handleAddNote,
            onHoldParagraph: handleHoldParagraph,
            onReleaseParagraph: handleReleaseParagraph
        )
        .transition(.opacity.animation(.easeInOut(duration: 0.2)))
    }
    
    // MARK: - Event Handlers
    
    private func handleFootnoteTap(_ id: String) {
        // Look up footnote content
        guard let content = viewModel.bookContent, let text = content.footnotes[id] else { return }
        
        selectedFootnoteText = text
        showFootnotePopup = true
        Haptics.medium()
    }
    
    private func handleScrollChange(_ index: Int) {
        viewModel.onScrollPositionChanged(newIndex: index)
        if viewModel.scrollTarget != nil {
            viewModel.scrollTarget = nil
        }
        if translationManager.displayMode != .off {
            translationManager.ensureTranslation(for: index)
        }
        checkMilestones(newIndex: index)
    }
    
    private func handleTranslateSelection(_ text: String) {
        guard !text.isEmpty else { return }
        
        // Pro users bypass energy check
        if !subscriptionManager.isPro {
            // Check if user has energy
            if !energyManager.canTranslate(charCount: text.count) {
                showOutOfEnergyOverlay = true
                Haptics.warning()
                return
            }
        }
        
        Haptics.medium()
        selectedTextOriginal = text
        isTranslatingSelection = true
        
        Task {
            do {
                // Consume energy for free users
                if !subscriptionManager.isPro {
                    _ = energyManager.consumeEnergy(charCount: text.count)
                }
                
                let translated = try await translationManager.translateSelection(text: text)
                await MainActor.run {
                    self.selectedTextTranslation = translated
                    self.isTranslatingSelection = false
                    self.showTranslationResult = true
                    Haptics.success()
                }
            } catch {
                await MainActor.run {
                    self.isTranslatingSelection = false
                    self.translationManager.errorMessage = "Не удалось перевести: \(error.localizedDescription)"
                    Haptics.error()
                }
            }
        }
    }
    
    private func handleAddToGlossary(_ text: String) {
        let cleanText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanText.isEmpty else { return }
        
        glossaryTermToAdd = cleanText
        // Check if there is already a translation to pre-fill? 
        // For now, leave empty or maybe pre-fill with existing translation if users selects translated text?
        // Assuming user selects ORIGINAL text essentially.
        glossaryTranslationInput = "" 
        
        showGlossaryAddAlert = true
        Haptics.medium()
    }
    
    private func handleShareQuote(_ text: String) {
        guard !text.isEmpty else { return }
        selectedQuoteText = text
        showQuotePreview = true
        Haptics.medium()
    }
    
    // MARK: - Annotation Handlers
    
    private func handleHighlightSelection(_ text: String, _ color: AnnotationColor, _ paragraphId: UUID, _ rangeLocation: Int, _ rangeLength: Int) {
        guard !text.isEmpty else { return }
        let service = AnnotationService(modelContainer: modelContext.container)
        
        do {
            try service.addHighlight(
                bookId: book.id,
                paragraphId: paragraphId,
                text: text,
                color: color,
                rangeLocation: rangeLocation,
                rangeLength: rangeLength
            )
            viewModel.loadAnnotations()
            viewModel.refreshAnnotationForParagraph(
                paragraphId,
                theme: theme,
                displayMode: translationManager.displayMode,
                glossary: translationManager.bookGlossary,
                currentTranslations: currentTranslations
            )
            Haptics.success()
        } catch {
            Log.error("Failed to add highlight: \(error.localizedDescription)", category: Log.database)
        }
    }
    
    private func handleAddNote(_ text: String, _ paragraphId: UUID, _ rangeLocation: Int, _ rangeLength: Int) {
        guard !text.isEmpty else { return }
        annotationSelectedText = text
        annotationParagraphId = paragraphId
        annotationRangeLocation = rangeLocation
        annotationRangeLength = rangeLength
        showAnnotationNoteEditor = true
        Haptics.medium()
    }
    
    // MARK: - Rewarded Ads
    
    private func showRewardedAd() {
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let viewController = windowScene.windows.first?.rootViewController else {
            return
        }
        
        adManager.showAd(from: viewController) { success in
            if success {
                Haptics.success()
                // Energy is automatically added by RewardedAdManager
            }
        }
    }
    
    private func handleTap(paragraphId: UUID?) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
            viewModel.showControls.toggle()
        }
        
        guard let pid = paragraphId,
              let pIndex = viewModel.paragraphIndexMap[pid] else { return }
        
        viewModel.currentVisibleIndex = pIndex
        if translationManager.displayMode != .off {
            translationManager.ensureTranslation(for: pIndex)
        }
    }
    
    private func handleHoldParagraph(paragraphId: UUID) {
        // Only trigger if in replacement mode and paragraph is translated
        guard translationManager.displayMode == .replace,
              translationManager.translations[paragraphId] != nil else { return }
        
        Task {
            await viewModel.setHeldParagraph(
                paragraphId,
                theme: theme,
                displayMode: translationManager.displayMode,
                glossary: translationManager.bookGlossary,
                currentTranslations: translationManager.translations
            )
            Haptics.medium()
        }
    }
    
    private func handleReleaseParagraph() {
        guard viewModel.heldParagraphId != nil else { return }
        
        Task {
            await viewModel.setHeldParagraph(
                nil,
                theme: theme,
                displayMode: translationManager.displayMode,
                glossary: translationManager.bookGlossary,
                currentTranslations: translationManager.translations
            )
        }
    }
    
    // MARK: - Progress Indicator
    
    private var progressIndicator: some View {
        let progress: Double
        if isPagedMode && !viewModel.pages.isEmpty {
            progress = Double(viewModel.currentPageIndex + 1) / Double(viewModel.pages.count)
        } else {
            let total = viewModel.bookContent?.paragraphs.count ?? 1
            progress = total > 0 ? Double(viewModel.currentVisibleIndex) / Double(total) : 0
        }
        
        return VStack {
            Spacer()
            progressBar(progress: progress)
        }
    }
    
    private func progressBar(progress: Double) -> some View {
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
                    .frame(width: geo.size.width * progress)
                    .animation(.easeOut(duration: 0.3), value: progress)
            }
        }
        .frame(height: 3)
        .padding(.horizontal, ReaderTheme.horizontalPadding)
        .padding(.bottom, 10)
        .opacity(0.7)
    }
    
    private func checkMilestones(newIndex: Int) {
        let total = viewModel.bookContent?.paragraphs.count ?? 0
        guard total > 0 else { return }
        
        let progress = Double(viewModel.currentVisibleIndex) / Double(total)
        
        // Use UserDefaults to track if milestones were already triggered for this book
        let bookId = book.id.uuidString
        let key50 = "milestone_50_\(bookId)"
        let key100 = "milestone_100_\(bookId)"
        
        if progress >= 0.5 && progress < 0.95 && !UserDefaults.standard.bool(forKey: key50) {
            createReadingEvent(type: "progress50")
            UserDefaults.standard.set(true, forKey: key50)
        } else if progress >= 0.95 && !UserDefaults.standard.bool(forKey: key100) {
            createReadingEvent(type: "finished")
            UserDefaults.standard.set(true, forKey: key100)
        }
    }
    
    private func createReadingEvent(type: String) {
        let event = SDReadingEvent(
            bookId: book.id,
            bookTitle: book.title,
            author: book.author,
            type: type
        )
        modelContext.insert(event)
        Haptics.success()
    }
}
