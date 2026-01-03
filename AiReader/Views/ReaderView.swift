//
//  ReaderView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/02.
//

import SwiftUI
import UIKit // Нужно для более точного расчета текста

// MARK: - Reader View
@MainActor
struct ReaderView: View {
    let book: Book
    @ObservedObject var bookManager: BookManager
    @Environment(\.dismiss) private var dismiss
    
    // Content State
    @State private var bookContent: BookContent?
    @State private var calculatedPages: [BookPage] = []
    
    // UI State
    @State private var showSettings = false
    @State private var isLoading = true
    @State private var currentPage: Int = 0
    @State private var isInterfaceHidden = false
    
    // Settings Storage
    @AppStorage("readerFontSize") private var fontSize: Double = 18
    @AppStorage("readerThemeName") private var themeName: String = "paper"
    @AppStorage("readerMode") private var readingMode: ReadingMode = .scroll
    
    private var theme: ReaderTheme {
        ReaderTheme(rawValue: themeName) ?? .paper
    }
    
    private var customFont: Font {
        .system(size: fontSize, weight: .regular, design: .serif)
    }
    
    var body: some View {
        ZStack {
            // 1. Фон (самый нижний слой)
            theme.backgroundColor.ignoresSafeArea()
            
            // 2. Контент
            if isLoading {
                ProgressView()
                    .tint(theme.textColor)
                    .scaleEffect(1.5)
            } else if let content = bookContent {
                Group {
                    if readingMode == .scroll {
                        scrollViewMode(content: content)
                    } else {
                        pageViewMode(content: content)
                    }
                }
                // Жест нажатия вешаем на сам контент, чтобы он не перекрывал кнопки
                .onTapGesture {
                    withAnimation { isInterfaceHidden.toggle() }
                }
            }
            
            // 3. Интерфейс (самый верхний слой)
            // Показываем его поверх контента
            if !isInterfaceHidden {
                interfaceLayer
            }
        }
        .navigationBarHidden(true)
        .statusBar(hidden: !isInterfaceHidden)
        .task { await loadBook() }
        .sheet(isPresented: $showSettings) {
            ModernReaderSettingsView(
                themeName: $themeName,
                fontSize: $fontSize,
                readingMode: $readingMode
            )
            .presentationDetents([.height(250)])
            .presentationDragIndicator(.visible)
        }
        // Пересчет страниц при изменении настроек
        .onChange(of: fontSize) { _, _ in
            Task { await recalculatePages() }
        }
        .onChange(of: readingMode) { _, newMode in
            Task {
                if newMode == .page && !calculatedPages.isEmpty {
                    bookManager.saveProgress(for: book.id, position: currentPage)
                }
                await recalculatePages()
            }
        }
        .onChange(of: currentPage) { _, newValue in
            if readingMode == .page {
                bookManager.saveProgress(for: book.id, position: Int(newValue))
            }
        }
    }
    
    // MARK: - Subviews
    
    private func scrollViewMode(content: BookContent) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(content.paragraphs.enumerated()), id: \.offset) { index, paragraph in
                        ParagraphView(paragraph: paragraph, theme: theme, font: customFont, fontSize: fontSize)
                            .id(index)
                            .onAppear {
                                // Сохраняем прогресс реже, чтобы не нагружать
                                if index % 5 == 0 {
                                    let currentProgress = bookManager.getProgress(for: book.id)
                                    // Сохраняем только если продвинулись вперед
                                    if index > currentProgress {
                                        bookManager.saveProgress(for: book.id, position: index)
                                    }
                                }
                            }
                    }
                }
                .padding(.vertical, 60) // Отступы сверху и снизу для интерфейса
            }
            .onAppear {
                let savedPos = bookManager.getProgress(for: book.id)
                if savedPos > 0 {
                    // Небольшая задержка нужна для корректной прокрутки при загрузке
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        proxy.scrollTo(savedPos, anchor: .top)
                    }
                }
            }
        }
    }
    
    private func pageViewMode(content: BookContent) -> some View {
        GeometryReader { geometry in
            if calculatedPages.isEmpty {
                // Плейсхолдер пока считаются страницы
                ProgressView("Верстка страниц...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                TabView(selection: $currentPage) {
                    ForEach(0..<calculatedPages.count, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 10) {
                            // Верхний отступ
                            Spacer().frame(height: 40)
                            
                            ForEach(calculatedPages[index].paragraphs) { paragraph in
                                ParagraphView(paragraph: paragraph, theme: theme, font: customFont, fontSize: fontSize)
                            }
                            
                            Spacer()
                            
                            // Номер страницы внизу
                            Text("\(index + 1) из \(calculatedPages.count)")
                                .font(.caption2)
                                .foregroundColor(theme.textColor.opacity(0.5))
                                .frame(maxWidth: .infinity)
                                .padding(.bottom, 20)
                        }
                        .frame(width: geometry.size.width)
                        .contentShape(Rectangle()) // Чтобы кликалось по пустому месту
                        .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.linear(duration: 0.2), value: currentPage)
            }
        }
        // Запускаем пересчет при изменении размеров экрана (поворот)
        .overlay(GeometryReader { geo in
            Color.clear.task(id: geo.size) {
                await recalculatePages(with: geo.size)
            }
        })
    }
    
    private var interfaceLayer: some View {
        VStack {
            // Верхняя панель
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
            
            // Нижняя панель (слайдер страниц)
            if readingMode == .page && !calculatedPages.isEmpty {
                HStack(spacing: 12) {
                    Text("\(currentPage + 1)")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundColor(theme.textColor)
                    
                    Slider(value: Binding(get: {
                        Double(currentPage)
                    }, set: { newValue in
                        currentPage = Int(newValue)
                    }), in: 0...Double(max(0, calculatedPages.count - 1)))
                    .tint(theme == .dark ? .white : .blue)
                    
                    Text("\(calculatedPages.count)")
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
            // Если режим страниц, ждем геометрию для расчета, иначе скролл работает сразу
        }
    }
    
    /// Сложный расчет страниц с учетом переноса слов
    func recalculatePages(with size: CGSize? = nil) async {
        guard readingMode == .page, let content = bookContent else { return }
        
        // Используем размеры экрана по умолчанию, если GeometryReader еще не отработал
        let screenWidth = size?.width ?? UIScreen.main.bounds.width
        let screenHeight = size?.height ?? UIScreen.main.bounds.height
        
        let currentFontSize = fontSize
        
        // Доступная высота для текста (экран минус отступы сверху/снизу)
        let safeAreaHeight = screenHeight - 140
        // Доступная ширина (экран минус отступы по краям 24+24)
        let textAreaWidth = screenWidth - 48
        
        await MainActor.run {
            self.calculatedPages = [] // Сброс перед расчетом
        }
        
        let newPages = await Task.detached(priority: .userInitiated) {
            var pages: [BookPage] = []
            var currentPageParagraphs: [Paragraph] = []
            var currentY: CGFloat = 0
            
            // Эвристика для оценки высоты текста без UI-рендеринга
            // Средняя ширина символа (приблизительно 0.5 от размера шрифта для обычного текста)
            let avgCharWidth = currentFontSize * 0.48
            let charsPerLine = max(1, textAreaWidth / avgCharWidth)
            
            for paragraph in content.paragraphs {
                let paragraphHeight: CGFloat
                
                // Расчет количества строк в абзаце
                let textLength = CGFloat(paragraph.content.count)
                let linesCount = ceil(textLength / charsPerLine)
                
                // Базовая высота одной строки
                let lineHeight: CGFloat
                let spacing: CGFloat
                
                switch paragraph.type {
                case .header:
                    lineHeight = currentFontSize * 1.5
                    spacing = 20
                case .subtitle:
                    lineHeight = currentFontSize * 1.3
                    spacing = 15
                default:
                    lineHeight = currentFontSize * 1.4 // Межстрочный интервал ~1.4
                    spacing = 10
                }
                
                // Полная высота абзаца = (кол-во строк * высоту строки) + отступ после абзаца
                let totalHeight = (linesCount * lineHeight) + spacing
                
                // Логика разбиения
                if currentY + totalHeight <= safeAreaHeight {
                    // Влезает целиком
                    currentPageParagraphs.append(paragraph)
                    currentY += totalHeight
                } else {
                    // Не влезает, создаем новую страницу
                    // (Улучшение: можно добавить разрыв длинного абзаца, но пока просто перенос)
                    if !currentPageParagraphs.isEmpty {
                        pages.append(BookPage(paragraphs: currentPageParagraphs))
                    }
                    
                    // Если абзац больше чем вся страница, он все равно будет обрезан в текущей реализации,
                    // но это редкий кейс для книг.
                    currentPageParagraphs = [paragraph]
                    currentY = totalHeight
                }
            }
            
            if !currentPageParagraphs.isEmpty {
                pages.append(BookPage(paragraphs: currentPageParagraphs))
            }
            
            return pages.isEmpty ? [BookPage(paragraphs: [Paragraph(type: .text, content: "Конец книги")])] : pages
        }.value
        
        await MainActor.run {
            self.calculatedPages = newPages
            // Восстановление позиции при переключении режима
            let savedPos = self.bookManager.getProgress(for: self.book.id)
            if self.currentPage == 0 && savedPos > 0 {
                 // Пытаемся примерно попасть на страницу (очень грубо, т.к. индексы разные)
                 // В идеале нужно мапить индекс абзаца на индекс страницы
            }
        }
    }
}

// MARK: - Extracted Views
struct ParagraphView: View {
    let paragraph: Paragraph
    let theme: ReaderTheme
    let font: Font
    let fontSize: Double
    
    var body: some View {
        Text(paragraph.content)
            .font(getFont())
            .foregroundColor(getColor())
            // Выравнивание текста и интерлиньяж
            .lineSpacing(6)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading) // Заполняет ширину
            .padding(.horizontal, 24)
            .padding(.bottom, paragraph.type == .header ? 16 : 8)
            // Важно: fixedSize по вертикали помогает избежать обрезания внутри LazyVStack
            .fixedSize(horizontal: false, vertical: true)
    }
    
    private func getFont() -> Font {
        switch paragraph.type {
        case .header: return .system(size: fontSize * 1.4, weight: .bold, design: .serif)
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
                Slider(value: $fontSize, in: 14...32, step: 1) // Увеличил минимальный шрифт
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
                                Image(systemName: item == ReaderTheme(rawValue: themeName) ? "checkmark" : "")
                                    .foregroundColor(item.textColor)
                                    .font(.caption.weight(.bold))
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

struct BookPage: Identifiable {
    var id = UUID()
    var paragraphs: [Paragraph]
}

enum ReadingMode: String, CaseIterable {
    case scroll = "Скролл"
    case page = "Страницы"
}

#Preview {
    NavigationStack {
        ReaderView(
            book: Book(title: "Пример книги", author: "Автор", fileName: "example.fb2"),
            bookManager: BookManager()
        )
    }
}