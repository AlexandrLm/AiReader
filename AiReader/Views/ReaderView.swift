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
    
    // Settings Storage
    @AppStorage("readerFontSize") private var fontSize: Double = 18
    @AppStorage("readerThemeName") private var themeName: String = "paper"
    @AppStorage("readerMode") private var readingMode: ReadingMode = .scroll
    
    private var theme: ReaderTheme {
        ReaderTheme(rawValue: themeName) ?? .paper
    }
    
    var body: some View {
        GeometryReader { outerGeo in
            ZStack {
                // 1. Фон
                theme.backgroundColor.ignoresSafeArea()
                
                // 2. Контент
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
                            pageViewMode(size: outerGeo.size)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation { isInterfaceHidden.toggle() }
                    }
                }
                
                // 3. Интерфейс
                if !isInterfaceHidden {
                    interfaceLayer
                }
            }
            // Первая загрузка книги и запуск пагинации, если размер уже известен
            .task {
                await loadBook()
                if readingMode == .page {
                    await paginate(size: outerGeo.size)
                }
            }
            // Реакция на изменение настроек и размера
            .onChange(of: fontSize) { _, _ in
                repaginateOrReload(size: outerGeo.size)
            }
            .onChange(of: themeName) { _, _ in
                if readingMode == .page {
                    repaginateOrReload(size: outerGeo.size)
                }
            }
            .onChange(of: readingMode) { _, newMode in
                if newMode == .page {
                    repaginateOrReload(size: outerGeo.size)
                }
            }
            .onChange(of: outerGeo.size) { _, newSize in
                if readingMode == .page {
                    repaginateOrReload(size: newSize)
                }
            }
            .onChange(of: currentPage) { _, newValue in
                if readingMode == .page && !paginatedText.isEmpty {
                    bookManager.saveProgress(for: book.id, position: newValue)
                }
            }
        }
        .navigationBarHidden(true)
        .statusBar(hidden: !isInterfaceHidden)
        .sheet(isPresented: $showSettings) {
            ModernReaderSettingsView(
                themeName: $themeName,
                fontSize: $fontSize,
                readingMode: $readingMode
            )
            .presentationDetents([.height(250)])
            .presentationDragIndicator(.visible)
        }
    }
    
    private func repaginateOrReload(size: CGSize) {
        Task {
            if readingMode == .page {
                await paginate(size: size)
            }
        }
    }
    
    // MARK: - Subviews
    
    private func scrollViewMode(content: BookContent) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(content.paragraphs.enumerated()), id: \.offset) { index, paragraph in
                        ScrollParagraphView(paragraph: paragraph, theme: theme, fontSize: fontSize)
                            .id(index)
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
                    // Текст страницы
                    Text(paginatedText[index])
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(.horizontal, 20)
                        .padding(.top, 60) // Отступ под шапку
                    
                    // Нижний отступ (номер страницы)
                    Spacer()
                    Text("\(index + 1) из \(paginatedText.count)")
                        .font(.caption2)
                        .foregroundColor(theme.textColor.opacity(0.5))
                        .padding(.bottom, 30)
                }
                .tag(index)
                .frame(width: size.width, height: size.height)
                .background(theme.backgroundColor)
                .clipped() // Важно для обрезки контента при свайпе
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .animation(.linear(duration: 0.2), value: currentPage)
    }
    
    private var interfaceLayer: some View {
        VStack {
            // Header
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
                Text(book.title)
                    .font(.headline)
                    .foregroundColor(theme.textColor)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .background(.ultraThinMaterial.opacity(0.5))
                    .cornerRadius(8)
                Spacer()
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
            
            // Footer (Slider)
            if readingMode == .page && !paginatedText.isEmpty {
                HStack(spacing: 12) {
                    Text("\(currentPage + 1)")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundColor(theme.textColor)
                    
                    Slider(value: Binding(get: {
                        Double(currentPage)
                    }, set: { newValue in
                        currentPage = Int(newValue)
                    }), in: 0...Double(max(0, paginatedText.count - 1)))
                    .tint(theme == .dark ? .white : .blue)
                    
                    Text("\(paginatedText.count)")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundColor(theme.textColor)
                }
                .padding()
                .padding(.bottom, 20)
                .background(.ultraThinMaterial)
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
        // Пропускаем пагинацию, если размер еще не определен (0 или очень маленький)
        guard size.width > 100 && size.height > 100 else { return }
        
        await MainActor.run { isPaginating = true }
        
        // Данные для передачи в изолированный класс
        let currentTheme = theme
        let currentFontSize = fontSize
        let currentTextColor = UIColor(theme.textColor)
        // Вычисляем размер текстового блока
        let textAreaSize = CGSize(width: size.width - 40, height: size.height - 110)
        
        // Detached Task для Swift 6: мы не захватываем self или MainActor context
        let resultPages = await Task.detached(priority: .userInitiated) {
            // Создаем новый экземпляр Paginator внутри задачи
            let paginator = TextPaginator(
                content: content,
                size: textAreaSize,
                theme: currentTheme,
                fontSize: currentFontSize,
                textColor: currentTextColor
            )
            return paginator.paginate()
        }.value
        
        await MainActor.run {
            self.paginatedText = resultPages
            self.isPaginating = false
            
            let savedPos = bookManager.getProgress(for: book.id)
            if savedPos < resultPages.count {
                self.currentPage = savedPos
            } else {
                self.currentPage = 0
            }
        }
    }
}

// MARK: - TextKit Paginator (Swift 6 Safe)

/// Класс для пагинации.
/// Помечен как @unchecked Sendable, так как мы гарантируем, что каждый экземпляр
/// используется только внутри одной Task и не разделяется между потоками.
/// Это решает проблему "Main actor-isolated...".
nonisolated(unsafe) final class TextPaginator: @unchecked Sendable {
    private let content: BookContent
    private let size: CGSize
    private let theme: ReaderTheme
    private let fontSize: Double
    private let textColor: UIColor
    
    init(content: BookContent, size: CGSize, theme: ReaderTheme, fontSize: Double, textColor: UIColor) {
        self.content = content
        self.size = size
        self.theme = theme
        self.fontSize = fontSize
        self.textColor = textColor
    }
    
    func paginate() -> [AttributedString] {
        // Подготовка строки (AttributedString из UIKit безопасен для создания в фоне)
        let fullAttributedText = NSMutableAttributedString()
        
        for paragraph in content.paragraphs {
            let attributes: [NSAttributedString.Key: Any] = getAttributes(for: paragraph.type)
            let text = paragraph.content + "\n"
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
        // UIColor и UIFont thread-safe для чтения/создания
        let uiColor = textColor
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
        
        return [
            .font: font,
            .foregroundColor: uiColor,
            .paragraphStyle: paragraphStyle
        ]
    }
}

// MARK: - Components

struct ScrollParagraphView: View {
    let paragraph: Paragraph
    let theme: ReaderTheme
    let fontSize: Double
    
    var body: some View {
        Text(paragraph.content)
            .font(getFont())
            .foregroundColor(getColor())
            .lineSpacing(6)
            .multilineTextAlignment(paragraph.type == .header ? .center : .leading)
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

struct ModernReaderSettingsView: View {
    @Binding var themeName: String
    @Binding var fontSize: Double
    @Binding var readingMode: ReadingMode
    
    var body: some View {
        VStack(spacing: 25) {
            Text("Настройки чтения")
                .font(.headline)
                .padding(.top)
            
            HStack(spacing: 20) {
                Image(systemName: "textformat.size.smaller")
                Slider(value: $fontSize, in: 14...32, step: 1)
                    .tint(.blue)
                Image(systemName: "textformat.size.larger")
            }
            .padding(.horizontal)
            
            HStack(spacing: 15) {
                ForEach(ReaderTheme.allCases) { item in
                    VStack {
                        Circle()
                            .fill(item.backgroundColor)
                            .frame(width: 50, height: 50)
                            .overlay(Circle().stroke(Color.gray.opacity(0.3), lineWidth: 1))
                            .overlay(
                                // ИСПРАВЛЕНИЕ: Не передаем пустую строку в Image(systemName:)
                                Group {
                                    if item == ReaderTheme(rawValue: themeName) {
                                        Image(systemName: "checkmark")
                                            .font(.caption.weight(.bold))
                                            .foregroundColor(item.textColor)
                                    }
                                }
                            )
                        Text(item.rawValue.capitalized)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .onTapGesture {
                        withAnimation { themeName = item.rawValue }
                    }
                }
            }
            
            Picker("Режим", selection: $readingMode) {
                Text("Скролл").tag(ReadingMode.scroll)
                Text("Страницы").tag(ReadingMode.page)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            
            Spacer()
        }
        .background(Color(uiColor: .systemBackground))
    }
}

enum ReadingMode: String, CaseIterable {
    case scroll = "Скролл"
    case page = "Страницы"
}

#Preview {
    NavigationStack {
        ReaderView(
            book: Book(title: "Тестовая книга", author: "Автор", fileName: "test.fb2"),
            bookManager: BookManager()
        )
    }
}
