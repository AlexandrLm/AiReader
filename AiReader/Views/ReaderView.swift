//
//  ReaderView.swift
//  AiReader
//
//  Created by Aleksandr on 1/2/26.
//

import SwiftUI
import UIKit

// MARK: - Enums (Definitions)
enum ReadingMode: String, CaseIterable {
    case scroll = "Скролл"
    case page = "Страницы"
}

// MARK: - Reader View
@MainActor
struct ReaderView: View {
    let book: Book
    @ObservedObject var bookManager: BookManager
    @Environment(\.dismiss) private var dismiss
    
    // Content State
    @State private var bookContent: BookContent?
    @State private var paginatedText: [AttributedString] = []
    
    // UI State
    @State private var showSettings = false
    @State private var isLoading = true
    @State private var isPaginating = false
    @State private var currentPage: Int = 0
    @State private var isInterfaceHidden = false
    
    // Translation State (New)
    @StateObject private var translationManager = TranslationManager()
    @State private var showTranslationMode = false // Переключатель Оригинал/Перевод
    
    // Settings Storage
    @AppStorage("readerFontSize") private var fontSize: Double = 18
    @AppStorage("readerThemeName") private var themeName: String = "paper"
    @AppStorage("readerMode") private var readingMode: ReadingMode = .scroll
    @AppStorage("openRouterApiKey") private var openRouterApiKey: String = ""
    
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
                
                // 3. Interface
                if !isInterfaceHidden {
                    interfaceLayer
                }
            }
            // Tasks & Changes
            .task {
                await loadBook()
                // Конфигурируем менеджер переводов после загрузки контента
                if let content = bookContent {
                    translationManager.configure(bookId: book.id, content: content, apiKey: openRouterApiKey)
                }
                if readingMode == .page {
                    await paginate(size: outerGeo.size)
                }
            }
            .onChange(of: fontSize) { _, _ in repaginateOrReload(size: outerGeo.size) }
            .onChange(of: themeName) { _, _ in if readingMode == .page { repaginateOrReload(size: outerGeo.size) } }
            .onChange(of: readingMode) { _, newMode in if newMode == .page { repaginateOrReload(size: outerGeo.size) } }
            .onChange(of: outerGeo.size) { _, newSize in if readingMode == .page { repaginateOrReload(size: newSize) } }
            .onChange(of: currentPage) { _, newValue in
                if readingMode == .page && !paginatedText.isEmpty {
                    bookManager.saveProgress(for: book.id, position: newValue)
                }
            }
            // При изменении API ключа или включении перевода, передаем ключ менеджеру
            .onChange(of: openRouterApiKey) { _, newKey in
                if let content = bookContent {
                    translationManager.configure(bookId: book.id, content: content, apiKey: newKey)
                }
            }
            // Триггер перевода при переключении режима или смене страницы
            .onChange(of: showTranslationMode) { _, isTranslation in
                if isTranslation && readingMode == .page {
                    // Немедленная пагинация с подменой текста
                    repaginateOrReload(size: outerGeo.size)
                }
                // В скролл режиме обновление происходит в onAppear параграфов
                if isTranslation {
                    let currentPos = bookManager.getProgress(for: book.id)
                    translationManager.ensureTranslation(for: currentPos)
                }
            }
            // При смене страницы (Page Mode) запускаем перевод для новой страницы
            .onChange(of: currentPage) { _, newVal in
                if showTranslationMode && readingMode == .page {
                    let approxIndex = newVal * 3 // Грубая оценка
                    translationManager.ensureTranslation(for: approxIndex)
                }
            }
        }
        .navigationBarHidden(true)
        .statusBar(hidden: !isInterfaceHidden)
        // Sheets
        .sheet(isPresented: $showSettings) {
            ModernReaderSettingsView(
                themeName: $themeName,
                fontSize: $fontSize,
                readingMode: $readingMode,
                apiKey: $openRouterApiKey
            )
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
        // Убрали .sheet(showTranslation) - оно больше не нужно
    }
    
    // MARK: - Extracted Views (To fix compiler type-check error)
    
    @ViewBuilder
    private func contentView(size: CGSize) -> some View {
        if isLoading {
            ProgressView("Загрузка книги...")
                .tint(theme.textColor)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if isPaginating && readingMode == .page {
            ProgressView("Верстка страниц...")
                .tint(theme.textColor)
                .scaleEffect(1.2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let content = bookContent {
            Group {
                if readingMode == .scroll {
                    scrollViewMode(content: content)
                } else {
                    pageViewMode(size: size)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation { isInterfaceHidden.toggle() }
            }
        }
    }
    
    private func repaginateOrReload(size: CGSize) {
        Task {
            if readingMode == .page {
                await paginate(size: size)
            }
        }
    }

    
    // MARK: - Subviews Implementation
    
    private func scrollViewMode(content: BookContent) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(content.paragraphs.enumerated()), id: \.offset) { index, paragraph in
                        // Передаем текущий перевод и режим
                        let translation = showTranslationMode ? translationManager.translations[paragraph.id] : nil
                        
                        ScrollParagraphView(
                            paragraph: paragraph,
                            theme: theme,
                            fontSize: fontSize,
                            translatedText: translation,
                            isLoadingTranslation: showTranslationMode && translation == nil
                        )
                        .id(index)
                        .onAppear {
                            // Запускаем перевод, когда параграф виден (особенно важные для контекста)
                            if showTranslationMode {
                                translationManager.ensureTranslation(for: index)
                            }
                        }
                    }
                }
                .padding(.vertical, 60)
            }
            .onAppear {
                let savedPos = bookManager.getProgress(for: book.id)
                if savedPos > 0 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        proxy.scrollTo(savedPos, anchor: .top)
                    }
                }
            }
        }
    }
    
    private func pageViewMode(size: CGSize) -> some View {
        TabView(selection: $currentPage) {
            ForEach(0..<paginatedText.count, id: \.self) { index in
                VStack {
                    Text(paginatedText[index])
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(.horizontal, 20)
                        .padding(.top, 60)
                    
                    Spacer()
                    Text("\(index + 1) из \(paginatedText.count)")
                        .font(.caption2)
                        .foregroundColor(theme.textColor.opacity(0.5))
                        .padding(.bottom, 30)
                }
                .tag(index)
                .frame(width: size.width, height: size.height)
                .background(theme.backgroundColor)
                .clipped()
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .animation(.linear(duration: 0.2), value: currentPage)
    }
    
    private var interfaceLayer: some View {
        VStack {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(theme.textColor)
                        .padding(12)
                        .background(.ultraThinMaterial)
                        .clipShape(Circle())
                }
                Spacer()
                
                // Кнопка-переключатель режима перевода
                Button {
                    showTranslationMode.toggle()
                    // При включении пытаемся сразу получить перевод для текущей позиции
                    if showTranslationMode {
                        let currentPos = readingMode == .page ? currentPage * 3 : bookManager.getProgress(for: book.id)
                        translationManager.ensureTranslation(for: currentPos)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "translate")
                        if showTranslationMode {
                            Text("RU")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.white)
                        } else {
                            Text("AI")
                                .font(.system(size: 10, weight: .bold))
                        }
                    }
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(showTranslationMode ? Color.blue : theme.textColor)
                    .padding(12)
                    .background(
                        Group {
                            if showTranslationMode {
                                Color.white
                            } else {
                                Color.black.opacity(0.1) // Equivalent to ultraThinMaterial for most contexts
                                    .background(.ultraThinMaterial)
                            }
                        }
                    )
                    .clipShape(Capsule())
                    .overlay(
                        Group {
                            if translationManager.isTranslating {
                                ProgressView()
                                    .scaleEffect(0.6)
                                    .tint(Color.blue)
                            }
                        }
                    )
                }
                .padding(.trailing, 8)
                // Показываем ошибку если она есть
                .alert("Ошибка перевода", isPresented: Binding(get: { translationManager.errorMessage != nil }, set: { _ in translationManager.errorMessage = nil })) {
                    Button("OK") { translationManager.errorMessage = nil }
                } message: {
                    Text(translationManager.errorMessage ?? "")
                }
                
                Button { showSettings.toggle() } label: {
                    Image(systemName: "textformat.size")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(theme.textColor)
                        .padding(12)
                        .background(.ultraThinMaterial)
                        .clipShape(Circle())
                }
            }
            .padding()
            
            Spacer()
            
            if readingMode == .page && !paginatedText.isEmpty {
                HStack(spacing: 12) {
                    Text("\(currentPage + 1)")
                        .font(.caption).monospacedDigit().foregroundColor(theme.textColor)
                    Slider(value: Binding(get: { Double(currentPage) }, set: { currentPage = Int($0) }), in: 0...Double(max(0, paginatedText.count - 1)))
                        .tint(theme == .dark ? .white : .blue)
                    Text("\(paginatedText.count)")
                        .font(.caption).monospacedDigit().foregroundColor(theme.textColor)
                }
                .padding().padding(.bottom, 20).background(.ultraThinMaterial)
            }
        }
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
    
    private func paginate(size: CGSize) async {
        guard let content = bookContent else { return }
        guard size.width > 100 && size.height > 100 else { return }
        
        await MainActor.run { isPaginating = true }
        
        let currentTheme = theme
        let currentFontSize = fontSize
        let textAreaSize = CGSize(width: size.width - 40, height: size.height - 110)
        
        // Передаем переводы и режим перевода в пагинатор
        let translations = translationManager.translations
        let useTranslation = showTranslationMode
        
        let resultPages = await Task.detached(priority: .userInitiated) {
            let paginator = TextPaginator(
                content: content,
                size: textAreaSize,
                theme: currentTheme,
                fontSize: currentFontSize,
                translations: translations,
                useTranslation: useTranslation
            )
            return paginator.paginate()
        }.value
        
        await MainActor.run {
            self.paginatedText = resultPages
            self.isPaginating = false
            let savedPos = bookManager.getProgress(for: book.id)
            self.currentPage = savedPos < resultPages.count ? savedPos : 0
        }
    }
}

// MARK: - Helper Views & Classes

struct ModernReaderSettingsView: View {
    @Binding var themeName: String
    @Binding var fontSize: Double
    @Binding var readingMode: ReadingMode
    @Binding var apiKey: String
    
    var body: some View {
        Form {
            Section("Вид") {
                HStack(spacing: 20) {
                    Image(systemName: "textformat.size.smaller")
                    Slider(value: $fontSize, in: 14...32, step: 1)
                    Image(systemName: "textformat.size.larger")
                }
                
                HStack(spacing: 15) {
                    ForEach(ReaderTheme.allCases) { item in
                        Circle()
                            .fill(item.backgroundColor)
                            .frame(width: 40, height: 40)
                            .overlay(Circle().stroke(Color.gray.opacity(0.3), lineWidth: 1))
                            .overlay(
                                Group {
                                    if item == ReaderTheme(rawValue: themeName) {
                                        Image(systemName: "checkmark").foregroundColor(item.textColor)
                                    }
                                }
                            )
                            .onTapGesture { withAnimation { themeName = item.rawValue } }
                    }
                }
                .padding(.vertical, 5)
            }
            
            Section("Режим чтения") {
                Picker("Режим", selection: $readingMode) {
                    Text("Скролл").tag(ReadingMode.scroll)
                    Text("Страницы").tag(ReadingMode.page)
                }
                .pickerStyle(.segmented)
            }
            
            Section("ИИ Перевод (OpenRouter)") {
                SecureField("API Key (sk-or...)", text: $apiKey)
                    .textContentType(.password)
                Link("Получить ключ", destination: URL(string: "https://openrouter.ai/keys")!)
                    .font(.caption)
            }
        }
    }
}

// MARK: - TextPaginator (FIXED for Swift 6)
// @unchecked Sendable решает проблему "Main actor-isolated..."
final class TextPaginator: @unchecked Sendable {
    private let content: BookContent
    private let size: CGSize
    private let theme: ReaderTheme
    private let fontSize: Double
    private let translations: [UUID: String] // Добавлено
    private let useTranslation: Bool // Добавлено
    
    init(content: BookContent, size: CGSize, theme: ReaderTheme, fontSize: Double, translations: [UUID: String] = [:], useTranslation: Bool = false) {
        self.content = content
        self.size = size
        self.theme = theme
        self.fontSize = fontSize
        self.translations = translations
        self.useTranslation = useTranslation
    }
    
    func paginate() -> [AttributedString] {
        let fullAttributedText = NSMutableAttributedString()
        
        for paragraph in content.paragraphs {
            let attributes: [NSAttributedString.Key: Any] = getAttributes(for: paragraph.type)
            
            // ЛОГИКА ПОДМЕНЫ ТЕКСТА
            var displayText = paragraph.content
            if useTranslation, let translation = translations[paragraph.id] {
                displayText = translation
            }
            
            let text = displayText + "\n"
            let attrString = NSAttributedString(string: text, attributes: attributes)
            fullAttributedText.append(attrString)
            
            if paragraph.type != .header {
                let spacer = NSAttributedString(string: "\n", attributes: [.font: UIFont.systemFont(ofSize: 4)])
                fullAttributedText.append(spacer)
            }
        }
        
        let layoutManager = NSLayoutManager()
        let textStorage = NSTextStorage(attributedString: fullAttributedText)
        textStorage.addLayoutManager(layoutManager)
        
        var pages: [AttributedString] = []
        var glyphRange = 0
        let numberOfGlyphs = layoutManager.numberOfGlyphs
        
        while glyphRange < numberOfGlyphs {
            let textContainer = NSTextContainer(size: size)
            textContainer.lineFragmentPadding = 0
            layoutManager.addTextContainer(textContainer)
            
            let range = layoutManager.glyphRange(for: textContainer)
            let pageText = fullAttributedText.attributedSubstring(from: range)
            
            if let swiftUIAttributed = try? AttributedString(pageText, including: \.uiKit) {
                pages.append(swiftUIAttributed)
            }
            
            glyphRange = NSMaxRange(range)
        }
        return pages.isEmpty ? [AttributedString("Конец")] : pages
    }
    
    private func getAttributes(for type: ParagraphType) -> [NSAttributedString.Key: Any] {
        let uiColor = UIColor(theme.textColor)
        let font: UIFont
        let paragraphStyle = NSMutableParagraphStyle()
        
        switch type {
        case .header:
            font = .systemFont(ofSize: fontSize * 1.5, weight: .bold)
            paragraphStyle.alignment = .center
            paragraphStyle.paragraphSpacing = 10
        case .subtitle:
            font = .systemFont(ofSize: fontSize * 1.2, weight: .semibold)
            paragraphStyle.alignment = .left
            paragraphStyle.paragraphSpacing = 8
        case .text:
            if let descriptor = UIFont.systemFont(ofSize: fontSize, weight: .regular).fontDescriptor.withDesign(.serif) {
                font = UIFont(descriptor: descriptor, size: fontSize)
            } else {
                font = .systemFont(ofSize: fontSize)
            }
            paragraphStyle.alignment = .justified
            paragraphStyle.lineHeightMultiple = 1.2
            paragraphStyle.paragraphSpacing = 6
            paragraphStyle.firstLineHeadIndent = 10
        }
        return [.font: font, .foregroundColor: uiColor, .paragraphStyle: paragraphStyle]
    }
}

struct ScrollParagraphView: View {
    let paragraph: Paragraph
    let theme: ReaderTheme
    let fontSize: Double
    let translatedText: String?
    let isLoadingTranslation: Bool
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Текст: Перевод или Оригинал
            if let translation = translatedText, !translation.isEmpty {
                // В режиме перевода
                Text(translation)
                    .font(getFont())
                    .foregroundColor(theme.textColor)
                    .lineSpacing(6)
                    .multilineTextAlignment(paragraph.type == .header ? .center : .leading)
            } else {
                // Оригинал (или оригинал пока переводится)
                Text(paragraph.content)
                    .font(getFont())
                    .foregroundColor(isLoadingTranslation ? .secondary : getColor())
                    .lineSpacing(6)
                    .multilineTextAlignment(paragraph.type == .header ? .center : .leading)
            }
            
            // Индикатор загрузки для этого абзаца
            if isLoadingTranslation {
                HStack {
                    ProgressView()
                        .scaleEffect(0.5)
                        .frame(height: 4)
                    Spacer()
                }
                .padding(.leading, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: paragraph.type == .header ? .center : .leading)
        .padding(.horizontal, 24)
        .padding(.bottom, paragraph.type == .header ? 16 : 8)
    }
    
    private func getFont() -> Font {
        switch paragraph.type {
        case .header: return .system(size: fontSize * 1.5, weight: .bold, design: .serif)
        case .subtitle: return .system(size: fontSize * 1.2, weight: .semibold, design: .serif)
        default: return .system(size: fontSize, weight: .regular, design: .serif)
        }
    }
    
    private func getColor() -> Color {
        return paragraph.type == .header ? theme.textColor : theme.textColor.opacity(0.9)
    }
}
