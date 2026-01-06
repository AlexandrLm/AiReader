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
    @State private var isLoading = true
    @State private var showControls = true
    
    // Progress State
    @State private var currentVisibleIndex: Int = 0
    
    // Translation State
    @StateObject private var translationManager = TranslationManager()
    @State private var showTranslationMode = false
    
    // Settings Storage
    @AppStorage("readerFontSize") private var fontSize: Double = 18
    @AppStorage("readerFontDesign") private var fontDesign: ReaderFont = .serif
    @AppStorage("readerThemeName") private var themeName: String = "paper"
    @AppStorage("openRouterApiKey") private var openRouterApiKey: String = ""
    @AppStorage("translationModel") private var translationModel: String = "xiaomi/mimo-v2-flash:free"
    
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
                
                // 3. Interface (HUD)
                if showControls {
                    interfaceLayer
                }
            }
            // Tasks & Changes
            .task {
                await loadBook()
                if let content = bookContent {
                    currentVisibleIndex = book.lastReadPosition
                    if book.totalParagraphs == 0 {
                        bookManager.saveProgress(for: book.id, position: book.lastReadPosition, total: content.paragraphs.count)
                    }
                    translationManager.configure(bookId: book.id, content: content, apiKey: openRouterApiKey, modelId: translationModel)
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
                    // FIXED: Calling function correctly
                    let currentPos = bookManager.getProgress(for: book.id)
                    translationManager.ensureTranslation(for: currentPos)
                }
            }
            .onDisappear {
                // FIXED: Calling function correctly
                bookManager.forceSave()
            }
        }
        .navigationBarHidden(true)
        .statusBar(hidden: !showControls)
        .sheet(isPresented: $showSettings) {
            AppearanceSettingsView(
                themeName: $themeName,
                fontSize: $fontSize,
                fontDesign: $fontDesign,
                apiKey: $openRouterApiKey,
                modelId: $translationModel
            )
            .presentationDetents([.medium])
            .presentationDragIndicator(.hidden)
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
            scrollViewMode(content: content)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showControls.toggle()
                    }
                }
        }
    }
    
    // MARK: - Subviews Implementation
    
    private func scrollViewMode(content: BookContent) -> some View {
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
                            translatedText: translation,
                            // ИСПРАВЛЕНИЕ: Спиннер показываем только если менеджер действительно работает
                            isLoadingTranslation: showTranslationMode && translation == nil && translationManager.isTranslating,
                            // FIX: Pass missing state variables
                            showTranslationMode: showTranslationMode,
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
    
    private var interfaceLayer: some View {
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(theme.textColor)
                }
                Spacer()
                Image(systemName: book.lastReadPosition > 0 ? "bookmark.fill" : "bookmark")
                    .foregroundColor(theme.tintColor)
                    .opacity(0.8)
            }
            .padding()
            .background(.ultraThinMaterial)
            .transition(.move(edge: .top).combined(with: .opacity))
            
            Spacer()
            
            VStack(spacing: 0) {
                Divider()
                HStack(spacing: 40) {
                    Button { showSettings.toggle() } label: {
                        Image(systemName: "textformat.size")
                            .font(.title2)
                    }
                    
                    Button {
                        showTranslationMode.toggle()
                        if showTranslationMode {
                            // FIXED: Calling function correctly
                            let currentPos = bookManager.getProgress(for: book.id)
                            translationManager.ensureTranslation(for: currentPos)
                        }
                    } label: {
                        Capsule()
                            .fill(showTranslationMode ? theme.tintColor : Color.gray.opacity(0.2))
                            .frame(width: 60, height: 32)
                            .overlay(
                                HStack(spacing: 2) {
                                    if translationManager.isTranslating {
                                        ProgressView()
                                            .scaleEffect(0.5)
                                            .tint(.white)
                                    } else {
                                        Text(showTranslationMode ? "RU" : "EN")
                                            .font(.caption.bold())
                                            .foregroundColor(showTranslationMode ? .white : theme.textColor)
                                    }
                                }
                            )
                    }
                    .alert("Ошибка перевода", isPresented: Binding(get: { translationManager.errorMessage != nil }, set: { _ in translationManager.errorMessage = nil })) {
                        Button("OK") { translationManager.errorMessage = nil }
                    } message: {
                        Text(translationManager.errorMessage ?? "")
                    }
                }
                .foregroundColor(theme.textColor)
                .padding(.vertical, 20)
                .padding(.bottom, 10)
            }
            .background(.ultraThinMaterial)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
        .edgesIgnoringSafeArea(.bottom)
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
    
    // Новая функция для обновления позиции с защитой от частых записей
    private func updateCurrentPosition(_ index: Int) {
        currentVisibleIndex = index
        
        // Сохраняем в BookManager (он в памяти),
        // запись на диск произойдет с задержкой (Debounce) или при выходе
        if let content = bookContent {
            // FIXED: Calling function correctly
            bookManager.saveProgress(for: book.id, position: index, total: content.paragraphs.count)
        }
    }
}

// MARK: - Helper Views & Classes

struct AppearanceSettingsView: View {
    @Binding var themeName: String
    @Binding var fontSize: Double
    @Binding var fontDesign: ReaderFont
    @Binding var apiKey: String
    @Binding var modelId: String
    
    let themes = ReaderTheme.allCases
    
    let models = [
        ("xiaomi/mimo-v2-flash:free", "Xiaomi Mimo (Бесплатно)"),
        ("google/gemini-flash-1.5", "Gemini Flash 1.5"),
        ("openai/gpt-4o-mini", "GPT-4o Mini"),
        ("anthropic/claude-3-haiku", "Claude 3 Haiku")
    ]
    
    var body: some View {
        VStack(spacing: 24) {
            Capsule()
                .fill(Color.gray.opacity(0.3))
                .frame(width: 40, height: 5)
                .padding(.top, 10)
            
            Text("Оформление")
                .font(.headline)
            
            HStack(spacing: 20) {
                Text("A").font(.system(size: 14))
                Slider(value: $fontSize, in: 14...32, step: 1)
                    .tint(.blue)
                Text("A").font(.system(size: 24))
            }
            .padding(.horizontal)
            
            Picker("Шрифт", selection: $fontDesign) {
                ForEach(ReaderFont.allCases) { font in
                    Text(font.rawValue).tag(font)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            
            HStack(spacing: 25) {
                ForEach(themes) { theme in
                    Circle()
                        .fill(theme.backgroundColor)
                        .frame(width: 45, height: 45)
                        .overlay(
                            Circle()
                                .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                        )
                        .overlay(
                            Image(systemName: "checkmark")
                                .foregroundColor(theme.textColor)
                                .opacity(themeName == theme.rawValue ? 1 : 0)
                        )
                        .onTapGesture {
                            withAnimation { themeName = theme.rawValue }
                        }
                }
            }
            .padding(.bottom, 10)
            
            Divider()
            
            VStack(alignment: .leading, spacing: 8) {
                Text("Модель перевода")
                    .font(.headline)
                
                Picker("Модель", selection: $modelId) {
                    ForEach(models, id: \.0) { id, name in
                        Text(name).tag(id)
                    }
                }
                .pickerStyle(.menu)
            }
            .padding(.horizontal)
            
            VStack(alignment: .leading, spacing: 8) {
                Text("API Key (OpenRouter)")
                    .font(.headline)
                SecureField("sk-or...", text: $apiKey)
                    .textContentType(.password)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Link("Получить ключ", destination: URL(string: "https://openrouter.ai/keys")!)
                    Spacer()
                    if modelId.contains("free") {
                        Text("Бесплатная модель")
                            .font(.caption)
                            .foregroundColor(.green)
                    }
                }
                .font(.caption)
                .foregroundColor(.blue)
            }
            .padding(.horizontal)
            .padding(.bottom, 20)
        }
        .background(Color(uiColor: .systemBackground))
    }
}

// MARK: - Justified Text Component
struct JustifiedText: UIViewRepresentable {
    var text: String
    var fontSize: Double
    var fontDesign: ReaderFont
    var textColor: Color
    
    func makeUIView(context: Context) -> UILabel {
        let label = UILabel()
        label.numberOfLines = 0
        label.textAlignment = .justified
        label.lineBreakMode = .byWordWrapping
        label.allowsDefaultTighteningForTruncation = true
        return label
    }
    
    func updateUIView(_ uiView: UILabel, context: Context) {
        uiView.text = text
        uiView.textColor = UIColor(textColor)
        uiView.font = getUIFont()
        uiView.preferredMaxLayoutWidth = UIScreen.main.bounds.width - 48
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
    let translatedText: String?
    let isLoadingTranslation: Bool
    
    // FIX: Added missing state variables as parameters
    let showTranslationMode: Bool
    let translationManager: TranslationManager
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            
            let textToShow = (translatedText != nil && !translatedText!.isEmpty) ? translatedText! : paragraph.content
            let isHeader = paragraph.type == .header
            let isSubtitle = paragraph.type == .subtitle
            let textColor = isHeader ? theme.textColor : theme.textColor.opacity(0.9)
            
            if isHeader || isSubtitle {
                Text(textToShow)
                    .font(getFont())
                    .foregroundColor(textColor)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                if isLoadingTranslation && translatedText == nil {
                    JustifiedText(
                        text: paragraph.content,
                        fontSize: fontSize,
                        fontDesign: fontDesign,
                        textColor: theme.textColor.opacity(0.5)
                    )
                } else if showTranslationMode && translatedText == nil && !translationManager.isTranslating {
                    // ИСПРАВЛЕНИЕ: Если режим перевода включен, но перевода нет и загрузка не идет (ошибка),
                    // показываем оригинал с предупреждающей подсветкой
                    JustifiedText(
                        text: paragraph.content,
                        fontSize: fontSize,
                        fontDesign: fontDesign,
                        textColor: theme.textColor.opacity(0.7)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(Color.orange.opacity(0.3), lineWidth: 1)
                    )
                } else {
                    JustifiedText(
                        text: textToShow,
                        fontSize: fontSize,
                        fontDesign: fontDesign,
                        textColor: theme.textColor
                    )
                }
            }
            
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
        case .header: return .system(size: fontSize * 1.5, weight: .bold, design: fontDesign.design)
        case .subtitle: return .system(size: fontSize * 1.2, weight: .semibold, design: fontDesign.design)
        default: return .system(size: fontSize, weight: .regular, design: fontDesign.design)
        }
    }
}
