//
//  ReaderView.swift
//  AiReader
//
//  Created by Aleksandr on 1/2/26.
//

import SwiftUI
import UIKit

// MARK: - Reader View
@MainActor
struct ReaderView: View {
    let book: Book
    
    // MARK: - Environment & State
    @EnvironmentObject var bookManager: BookManager
    @Environment(\.dismiss) private var dismiss
    
    // Content State
    @State private var bookContent: BookContent?
    
    // UI State
    @State private var showSettings = false
    @State private var showTOC = false
    @State private var isLoading = true
    @State private var showControls = true
    
    // Progress State
    @State private var currentVisibleIndex: Int = 0
    @State private var scrollTarget: Int? // For programmatic scrolling
    
    // Pagination State
    @State private var pages: [Page] = []
    @State private var currentPageIndex: Int = 0
    @State private var isPaginationCalculating = false
    @State private var paginationService = PaginationService()
    
    // Translation State
    @StateObject private var translationManager = TranslationManager()
    @State private var showTranslationMode = false
    
    // Settings Storage
    @AppStorage("readerFontSize") private var fontSize: Double = 18
    @AppStorage("readerFontDesign") private var fontDesign: ReaderFont = .serif
    @AppStorage("readerThemeName") private var themeName: String = "paper"
    @AppStorage("openRouterApiKey") private var openRouterApiKey: String = ""
    @AppStorage("translationModel") private var translationModel: String = "xiaomi/mimo-v2-flash:free"
    @AppStorage("readerLineSpacing") private var lineSpacing: Double = 6
    @AppStorage("readerParagraphSpacing") private var paragraphSpacing: Double = 16
    @AppStorage("readerParallelMode") private var parallelMode: Bool = false
    
    @AppStorage("readerModePaged") private var isPagedMode: Bool = true // Default to Paged
    
    private var theme: ReaderTheme {
        ReaderTheme(rawValue: themeName) ?? .paper
    }
    
    var body: some View {
        GeometryReader { outerGeo in
            ZStack {
                // 1. Background
                theme.backgroundColor.ignoresSafeArea()
                
                // 2. Content
                contentView(size: outerGeo.size)
                
                // 3. Floating Interface (HUD)
                if showControls {
                    floatingInterface
                }
                
                // 4. Progress Bar (always visible but subtle)
                VStack {
                    Spacer()
                    progressIndicator
                }
            }
            .navigationBarHidden(true)
            .statusBar(hidden: !showControls)
            // Tasks & Changes
            .task {
                await loadBook()
                if let content = bookContent {
                    // Restore position
                    currentVisibleIndex = book.lastReadPosition
                    
                    if book.totalParagraphs == 0 {
                        let totalCount = content.paragraphs.count
                        self.bookManager.saveProgress(for: self.book.id, position: self.book.lastReadPosition, total: totalCount)
                    }
                    translationManager.configure(bookId: book.id, content: content, apiKey: openRouterApiKey, modelId: translationModel)
                    
                    // Initial Pagination if needed
                    if isPagedMode {
                        await calculatePages(size: outerGeo.size)
                        // Restore page index based on paragraph index
                        restorePageIndex()
                    }
                }
            }
            .onChange(of: openRouterApiKey) { _, newKey in
                if let content = bookContent {
                    translationManager.configure(bookId: book.id, content: content, apiKey: newKey, modelId: translationModel)
                }
            }
            .onChange(of: translationModel) { _, newModel in
                if let content = bookContent {
                    translationManager.configure(bookId: book.id, content: content, apiKey: openRouterApiKey, modelId: newModel)
                }
            }
            .onChange(of: showTranslationMode) { _, isTranslation in
                if isTranslation {
                    // Start translation when mode is activated
                    let currentPos = isPagedMode ? (pages.isEmpty ? 0 : pages[currentPageIndex].startParagraphIndex) : currentVisibleIndex
                    translationManager.ensureTranslation(for: currentPos)
                }
            }
            // Recalculate pages on settings change
            .onChange(of: fontSize) { _, _ in rePaginate(size: outerGeo.size) }
            .onChange(of: fontDesign) { _, _ in rePaginate(size: outerGeo.size) }
            .onChange(of: lineSpacing) { _, _ in rePaginate(size: outerGeo.size) }
            .onChange(of: paragraphSpacing) { _, _ in rePaginate(size: outerGeo.size) }
            .onChange(of: isPagedMode) { _, newMode in
                if newMode {
                   rePaginate(size: outerGeo.size)
                } else {
                   // Switching to Scroll: Scroll to current page's start paragraph
                   if !pages.isEmpty && currentPageIndex < pages.count {
                       scrollTarget = pages[currentPageIndex].startParagraphIndex
                       currentVisibleIndex = scrollTarget ?? 0
                   }
                }
            }
            // Sync Page Index -> Paragraph Index
            .onChange(of: currentPageIndex) { _, newIndex in
                 if isPagedMode && !pages.isEmpty && newIndex < pages.count {
                     let page = pages[newIndex]
                     // We track the *start* paragraph of the page as the "read" position
                     updateCurrentPosition(page.startParagraphIndex)
                     
                     // Also trigger translation check if needed
                     if showTranslationMode {
                         translationManager.ensureTranslation(for: page.startParagraphIndex)
                     }
                 }
            }
            .onDisappear {
                let manager = self.bookManager
                manager.forceSave()
            }
        }
        .sheet(isPresented: $showSettings) {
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
        .sheet(isPresented: $showTOC) {
            if let content = bookContent {
                // Determine current index to highlight
                let currentIndex = isPagedMode && !pages.isEmpty 
                    ? pages[currentPageIndex].startParagraphIndex 
                    : currentVisibleIndex
                
                ChaptersView(chapters: content.chapters, currentParagraphIndex: currentIndex) { index in
                     showTOC = false
                     DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                         navigateToParagraph(index)
                     }
                }
            }
        }
    }
    
    // MARK: - Logic Helpers
    
    private func rePaginate(size: CGSize) {
        guard isPagedMode else { return }
        Task {
            // Save current relative position (percentage)
            let oldProgress = book.totalParagraphs > 0 ? Double(currentVisibleIndex) / Double(book.totalParagraphs) : 0
            
            await calculatePages(size: size)
            
            // Restore position approximately
            if !pages.isEmpty {
                 let targetPara = Int(Double(book.totalParagraphs) * oldProgress)
                 navigateToParagraph(targetPara)
            }
        }
    }
    
    private func calculatePages(size: CGSize) async {
        guard let content = bookContent else { return }
        
        // Indicate loading if it takes time
        isPaginationCalculating = true
        
        let newPages = await paginationService.paginate(
            content: content,
            bookId: book.id,
            size: size,
            fontSize: fontSize,
            fontDesign: fontDesign,
            lineSpacing: lineSpacing,
            paragraphSpacing: paragraphSpacing
        )
        
        await MainActor.run {
            self.pages = newPages
            self.isPaginationCalculating = false
        }
    }
    
    private func restorePageIndex() {
        // Find page containing currentVisibleIndex
        if let idx = pages.firstIndex(where: { $0.startParagraphIndex <= currentVisibleIndex && $0.endParagraphIndex >= currentVisibleIndex }) {
            currentPageIndex = idx
        } else {
            // fallback
            currentPageIndex = 0
        }
    }
    
    private func navigateToParagraph(_ index: Int) {
        currentVisibleIndex = index
        updateCurrentPosition(index)
        
        if isPagedMode {
            // Find page
             if let pageIdx = pages.firstIndex(where: { $0.startParagraphIndex <= index && $0.endParagraphIndex >= index }) {
                 currentPageIndex = pageIdx
             } else if let pageIdx = pages.firstIndex(where: { $0.startParagraphIndex >= index }) {
                 // Closest next page
                 currentPageIndex = pageIdx
             } else {
                 currentPageIndex = pages.count - 1
             }
        } else {
            scrollTarget = index
        }
    }
    
    // MARK: - Extracted Views
    
    @ViewBuilder
    private func contentView(size: CGSize) -> some View {
        if isLoading {
            ProgressView("Загрузка книги...")
                .tint(theme.textColor)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let content = bookContent {
            Group {
                if isPagedMode {
                    if isPaginationCalculating {
                         ProgressView("Верстка страниц...")
                            .tint(theme.textColor)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if pages.isEmpty {
                         Text("Ошибка верстки")
                    } else {
                        // Page View Mode
                        PageViewController(
                            pages: pages,
                            currentPageIndex: $currentPageIndex,
                            theme: theme,
                            fontSize: fontSize,
                            fontDesign: fontDesign,
                            lineSpacing: lineSpacing,
                            paragraphSpacing: paragraphSpacing,
                            width: size.width - 40, // Padding logic from service
                            totalPages: pages.count,
                            translationManager: translationManager,
                            showTranslationMode: showTranslationMode,
                            parallelMode: parallelMode
                        )
                        .id("page_vc") // Force recreate on big changes?
                        .onTapGesture {
                             withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                 showControls.toggle()
                             }
                        }
                    }
                } else {
                    // Scroll Mode
                    scrollViewMode(content: content, size: size)
                        .contentShape(Rectangle()) // Ensure tap area covers screen
                        .onTapGesture {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                showControls.toggle()
                            }
                        }
                }
            }
        }
    }
    
    // MARK: - Subviews Implementation
    
    private func scrollViewMode(content: BookContent, size: CGSize) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(content.paragraphs.enumerated()), id: \.offset) { index, paragraph in
                        let translation = showTranslationMode ? translationManager.translations[paragraph.id] : nil
                        
                        ScrollParagraphView(
                            paragraph: paragraph,
                            theme: theme,
                            fontSize: fontSize,
                            fontDesign: fontDesign,
                            lineSpacing: lineSpacing,
                            paragraphSpacing: paragraphSpacing,
                            translatedText: translation,
                            // Show spinner only if actively translating and no text yet
                            isLoadingTranslation: showTranslationMode && translation == nil && translationManager.isTranslating,
                            showTranslationMode: showTranslationMode,
                            parallelMode: parallelMode,
                            width: size.width - 40, // More padding
                            translationManager: translationManager
                        )
                        .id(index)
                        .onAppear {
                            updateCurrentPosition(index)
                            
                            if showTranslationMode {
                                translationManager.ensureTranslation(for: index)
                            }
                        }
                    }
                }
                .padding(.vertical, 80) // Add padding for floating controls
            }
            .onAppear {
                let savedPos = bookManager.getProgress(for: book.id)
                if savedPos > 0 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        proxy.scrollTo(savedPos, anchor: .top)
                    }
                }
            }
            .onChange(of: scrollTarget) { _, target in
                if let target = target {
                    withAnimation {
                         proxy.scrollTo(target, anchor: .top)
                    }
                    scrollTarget = nil // Reset
                }
            }
        }
    }
    
    // MARK: - Floating Interface
    
    private var floatingInterface: some View {
        ZStack {
            // Top Bar - Split Capsules
            VStack {
                HStack {
                    // Back Button Capsule
                    Button { dismiss() } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 16, weight: .bold))
                            Text("С полки")
                                .font(.caption)
                                .fontWeight(.medium)
                        }
                        .foregroundColor(theme.textColor)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial)
                        .cornerRadius(20)
                        .shadow(color: .black.opacity(0.1), radius: 5, y: 2)
                    }
                    
                    Spacer()
                    
                    // Bookmark / Info Capsule
                    HStack(spacing: 8) {
                        Image(systemName: "book.fill")
                            .font(.caption)
                        
                        // Progress Text
                        let progress = isPagedMode 
                            ? (pages.isEmpty ? 0 : Double(currentPageIndex + 1) / Double(pages.count))
                            : (book.totalParagraphs > 0 ? Double(currentVisibleIndex) / Double(book.totalParagraphs) : 0)
                        
                        Text("\(Int(progress * 100))%")
                            .font(.caption.monospacedDigit())
                            .fontWeight(.semibold)
                    }
                    .foregroundColor(theme.textColor.opacity(0.8))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial)
                    .cornerRadius(20)
                    .shadow(color: .black.opacity(0.1), radius: 5, y: 2)
                }
                .padding(.horizontal)
                .padding(.top, 50) // Adjust for safe area
                
                Spacer()
                
                // Bottom Control Island
                HStack(spacing: 20) {
                    // TOC Button
                    Button { showTOC.toggle() } label: {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 20))
                            .frame(width: 44, height: 44)
                            .foregroundColor(theme.textColor)
                    }
                    
                    // Divider
                    Rectangle()
                        .fill(theme.textColor.opacity(0.2))
                        .frame(width: 1, height: 24)
                    
                    // Settings Button
                    Button { showSettings.toggle() } label: {
                        Image(systemName: "textformat.size")
                            .font(.system(size: 20))
                            .frame(width: 44, height: 44)
                            .foregroundColor(theme.textColor)
                    }
                    
                    // Divider
                    Rectangle()
                        .fill(theme.textColor.opacity(0.2))
                        .frame(width: 1, height: 24)
                    
                    // Translation Toggle
                    Button {
                        showTranslationMode.toggle()
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        if showTranslationMode {
                             // Re-check translation for current spot
                             let currentPos = isPagedMode ? (pages.isEmpty ? 0 : pages[currentPageIndex].startParagraphIndex) : currentVisibleIndex
                             translationManager.ensureTranslation(for: currentPos)
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if translationManager.isTranslating && showTranslationMode {
                                ProgressView()
                                    .scaleEffect(0.7)
                                    .tint(themeName == "nord" ? .white : .blue)
                            } else {
                                Image(systemName: showTranslationMode ? "translate" : "globe")
                                    .font(.system(size: 18))
                            }
                            
                            Text(showTranslationMode ? "RU" : "EN")
                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(showTranslationMode ? Color.blue.opacity(0.2) : Color.clear)
                        )
                        .foregroundColor(showTranslationMode ? .blue : theme.textColor)
                    }
                }
                .padding(8)
                .background(.ultraThinMaterial)
                .cornerRadius(32)
                .shadow(color: .black.opacity(0.15), radius: 10, y: 5)
                .padding(.bottom, 20)
                
                // Error Toast (if any)
                if let error = translationManager.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.white)
                        .padding(12)
                        .background(Color.red.opacity(0.8))
                        .cornerRadius(12)
                        .padding(.horizontal)
                        .onTapGesture {
                            translationManager.errorMessage = nil
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
    }
    
    private var progressIndicator: some View {
        let progress = isPagedMode 
            ? (pages.isEmpty ? 0 : Double(currentPageIndex) / Double(pages.count))
            : (book.totalParagraphs > 0 ? Double(currentVisibleIndex) / Double(book.totalParagraphs) : 0)

        return GeometryReader { geo in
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
        .opacity(showControls ? 0.0 : 0.6) // Show when controls are HIDDEN
        .animation(.easeInOut, value: showControls)
    }
    
    // MARK: - Logic
    
    func loadBook() async {
        if let content = bookManager.loadContent(for: book) {
            await MainActor.run {
                self.bookContent = content
                self.isLoading = false
            }
        }
    }
    
    private func updateCurrentPosition(_ index: Int) {
        currentVisibleIndex = index
        
        if let content = self.bookContent {
            let totalCount = content.paragraphs.count
            self.bookManager.saveProgress(for: self.book.id, position: index, total: totalCount)
        }
    }
}

// MARK: - Appearance & Settings

struct AppearanceSettingsView: View {
    @Binding var themeName: String
    @Binding var fontSize: Double
    @Binding var fontDesign: ReaderFont
    @Binding var lineSpacing: Double
    @Binding var paragraphSpacing: Double
    @Binding var parallelMode: Bool
    @Binding var apiKey: String
    @Binding var modelId: String
    
    @Binding var isPagedMode: Bool
    
    var onClearTranslations: () -> Void
    
    let themes = ReaderTheme.allCases
    
    let models = [
        ("nex-agi/deepseek-v3.1-nex-n1:free", "DeepSeek V3.1 Nex (Бесплатно)"),
        ("xiaomi/mimo-v2-flash:free", "Xiaomi Mimo (Бесплатно)"),
        ("z-ai/glm-4.5-air:free", "GLM 4.5 Air (Бесплатно)"),
        ("tngtech/deepseek-r1t2-chimera:free", "DeepSeek R1 Chimera (Бесплатно)"),
        ("deepseek/deepseek-r1-0528:free", "DeepSeek R1 (Бесплатно)")
    ]
    
    var body: some View {
        NavigationView {
             Form {
                Section(header: Text("Режим чтения")) {
                    Picker("Режим", selection: $isPagedMode) {
                        Text("Страницы").tag(true)
                        Text("Свиток").tag(false)
                    }
                    .pickerStyle(.segmented)
                }
                 
                Section(header: Text("Оформление текста")) {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Image(systemName: "textformat.size")
                                .foregroundStyle(.blue)
                            Slider(value: $fontSize, in: 14...36, step: 1)
                            Text("\(Int(fontSize))")
                                .font(.caption.monospacedDigit())
                        }
                        
                        Picker("Шрифт", selection: $fontDesign) {
                            ForEach(ReaderFont.allCases) { font in
                                Text(font.rawValue).tag(font)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(.vertical, 8)
                }
                 
                Section(header: Text("Отступы")) {
                    HStack {
                        Image(systemName: "arrow.up.and.down.text.horizontal")
                        Slider(value: $lineSpacing, in: 0...16, step: 1)
                    }
                    HStack {
                        Image(systemName: "paragraphsign")
                        Slider(value: $paragraphSpacing, in: 4...40, step: 2)
                    }
                }
                
                Section(header: Text("Тема")) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 16) {
                            ForEach(themes) { theme in
                                Circle()
                                    .fill(theme.backgroundColor)
                                    .frame(width: 44, height: 44)
                                    .overlay(
                                        Circle()
                                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                                    )
                                    .overlay(
                                        Image(systemName: "checkmark")
                                            .font(.headline)
                                            .foregroundColor(theme.textColor)
                                            .opacity(themeName == theme.rawValue ? 1 : 0)
                                    )
                                    .onTapGesture {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        withAnimation { themeName = theme.rawValue }
                                    }
                            }
                        }
                        .padding(.vertical, 8)
                    }
                }
                
                Section(header: Text("AI Переводчик")) {
                    Toggle(isOn: $parallelMode) {
                        Label("Параллельный режим", systemImage: "doc.on.doc")
                    }
                    
                    Picker("Модель", selection: $modelId) {
                        ForEach(models, id: \.0) { id, name in
                            Text(name).tag(id)
                        }
                    }
                    
                    VStack(alignment: .leading) {
                        Text("OpenRouter API Key")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        SecureField("sk-or-...", text: $apiKey)
                            .textContentType(.password)
                    }
                    
                    if modelId.contains("free") {
                         Text("Бесплатный лимит может быть ограничен.")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                    
                    Button(role: .destructive) {
                        onClearTranslations()
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    } label: {
                        Label("Сбросить переводы", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Justified Text Component
struct JustifiedText: UIViewRepresentable {
    var text: String
    var fontSize: Double
    var fontDesign: ReaderFont
    var lineSpacing: Double
    var textColor: Color
    var width: CGFloat
    
    func makeUIView(context: Context) -> UILabel {
        let label = UILabel()
        label.numberOfLines = 0
        label.textAlignment = .justified
        label.lineBreakMode = .byWordWrapping
        label.allowsDefaultTighteningForTruncation = true
        return label
    }
    
    func updateUIView(_ uiView: UILabel, context: Context) {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = CGFloat(lineSpacing)
        paragraphStyle.alignment = .justified
        // Hyphenation factor for better block text
        paragraphStyle.hyphenationFactor = 1.0
        
        let attributes: [NSAttributedString.Key: Any] = [
            .font: getUIFont(),
            .foregroundColor: UIColor(textColor),
            .paragraphStyle: paragraphStyle
        ]
        
        uiView.attributedText = NSAttributedString(string: text, attributes: attributes)
        uiView.preferredMaxLayoutWidth = width
    }
    
    private func getUIFont() -> UIFont {
        let size = CGFloat(fontSize)
        switch fontDesign {
        case .serif:
            if let descriptor = UIFont.systemFont(ofSize: size).fontDescriptor.withDesign(.serif) {
                return UIFont(descriptor: descriptor, size: size)
            }
            return UIFont.systemFont(ofSize: size)
        case .rounded:
            if let descriptor = UIFont.systemFont(ofSize: size).fontDescriptor.withDesign(.rounded) {
                return UIFont(descriptor: descriptor, size: size)
            }
            return UIFont.systemFont(ofSize: size)
        case .system:
            return UIFont.systemFont(ofSize: size)
        }
    }
}

struct ScrollParagraphView: View {
    let paragraph: Paragraph
    let theme: ReaderTheme
    let fontSize: Double
    let fontDesign: ReaderFont
    let lineSpacing: Double
    let paragraphSpacing: Double
    let translatedText: String?
    let isLoadingTranslation: Bool
    
    let showTranslationMode: Bool
    let parallelMode: Bool
    let width: CGFloat
    let translationManager: TranslationManager
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            
            let textToShow = (translatedText != nil && !translatedText!.isEmpty) ? translatedText! : paragraph.content
            let isHeader = paragraph.type == .header
            let isSubtitle = paragraph.type == .subtitle
            let textColor = isHeader ? theme.textColor : theme.textColor.opacity(0.9)
            
            if isHeader || isSubtitle {
                // Headers are usually center aligned or strictly left
                Text(textToShow)
                    .font(getFont())
                    .foregroundColor(textColor)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    // Visual "New Page": Add significant top padding
                    // Only if it's NOT the very first paragraph (index 0) - but we don't have index here easily
                    // We can just add it generally, the first one will slide up initially anyway.
                    .padding(.top, isHeader ? 60 : 30) // More padding for headers
                    .padding(.bottom, 20)
            } else {
                if isLoadingTranslation && translatedText == nil {
                    // Shimmer Effect instead of simple spinner
                    RoundedRectangle(cornerRadius: 4)
                        .fill(theme.textColor.opacity(0.1))
                        .frame(height: 20)
                        .padding(.vertical, 2)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(theme.textColor.opacity(0.1))
                        .frame(height: 20)
                        .padding(.vertical, 2)
                        .padding(.trailing, 40)
                        
                } else if showTranslationMode && translatedText == nil && !translationManager.isTranslating {
                    // Translation Failed or Missing -> Show Original with warning style
                    JustifiedText(
                        text: paragraph.content,
                        fontSize: fontSize,
                        fontDesign: fontDesign,
                        lineSpacing: lineSpacing,
                        textColor: theme.textColor.opacity(0.7),
                        width: width
                    )
                    .padding(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.orange.opacity(0.3), lineWidth: 1)
                    )
                } else if showTranslationMode && parallelMode && (translatedText != nil && !translatedText!.isEmpty) {
                    VStack(alignment: .leading, spacing: 12) {
                        JustifiedText(
                            text: paragraph.content,
                            fontSize: fontSize * 0.9,
                            fontDesign: fontDesign,
                            lineSpacing: lineSpacing,
                            textColor: theme.textColor.opacity(0.6),
                            width: width
                        )
                        
                        Divider().opacity(0.2)
                        
                        JustifiedText(
                            text: translatedText!,
                            fontSize: fontSize,
                            fontDesign: fontDesign,
                            lineSpacing: lineSpacing,
                            textColor: theme.textColor,
                            width: width
                        )
                    }
                    .padding(12)
                    .background(theme.textColor.opacity(0.03))
                    .cornerRadius(8)
                    
                } else {
                    // Normal Text
                    JustifiedText(
                        text: textToShow,
                        fontSize: fontSize,
                        fontDesign: fontDesign,
                        lineSpacing: lineSpacing,
                        textColor: theme.textColor,
                        width: width
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: paragraph.type == .header ? .center : .leading)
        .padding(.horizontal, 20)
        .padding(.bottom, paragraph.type == .header ? 20 : paragraphSpacing)
    }
    
    private func getFont() -> Font {
        switch paragraph.type {
        case .header: return .system(size: fontSize * 1.5, weight: .bold, design: fontDesign.design)
        case .subtitle: return .system(size: fontSize * 1.2, weight: .semibold, design: fontDesign.design)
        default: return .system(size: fontSize, weight: .regular, design: fontDesign.design)
        }
    }
}

// MARK: - Chapters View (TOC)
struct ChaptersView: View {
    let chapters: [Chapter]
    let currentParagraphIndex: Int
    let onSelect: (Int) -> Void
    
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
             List {
                 if chapters.isEmpty {
                     Text("Содержание отсутствует")
                         .foregroundColor(.secondary)
                         .listRowBackground(Color.clear)
                 } else {
                     ForEach(chapters) { chapter in
                         Button {
                             onSelect(chapter.startIndex)
                         } label: {
                             HStack {
                                 Text(chapter.title)
                                     .font(.headline)
                                     .foregroundColor(.primary)
                                     .multilineTextAlignment(.leading)
                                 
                                 Spacer()
                                 
                                 // Show "current" indicator if this chapter is active
                                 // Simple logic: if paragraph index is >= start and < next start
                                 // But here we just check closest start
                             }
                             .padding(.vertical, 4)
                         }
                     }
                 }
            }
            .navigationTitle("Содержание")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }
}
