//
//  ReaderView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/02.
//

import SwiftUI

// MARK: - Reading Mode Enum
enum ReadingMode: String, CaseIterable {
    case scroll = "Скролл"
    case page = "Страницы"
}

// MARK: - Reader View
struct ReaderView: View {
    let book: Book
    @ObservedObject var bookManager: BookManager
    @Environment(\.dismiss) private var dismiss

    init(book: Book, bookManager: BookManager) {
        self.book = book
        self.bookManager = bookManager
    }
    
    @State private var bookContent: BookContent?
    @State private var fontSize: CGFloat = 18
    @State private var showSettings = false
    @State private var isLoading = true
    
    // Режим чтения
    @State private var readingMode: ReadingMode = .scroll
    @State private var currentPage: Int = 0
    
    // Храним рассчитанные страницы
    @State private var calculatedPages: [String] = []
    
    // Настройки шрифта
    @AppStorage("readerFontSize") private var savedFontSize: Double = 18
    @AppStorage("readerFontFamily") private var fontFamily: String = "system"
    @AppStorage("readerLineSpacing") private var lineSpacing: Double = 5
    @AppStorage("readerTheme") private var readerTheme: String = "system"
    
    // Настройки страницы
    @AppStorage("readerPageHeight") private var pageHeight: Double = 800
    
    // Состояние UI
    @State private var showControls = false
    @State private var calculationTask: Task<Void, Never>?
    
    // MARK: - Computed Properties
    private var backgroundColor: Color {
        switch readerTheme {
        case "sepia":
            return Color(red: 0.96, green: 0.91, blue: 0.82)
        case "dark":
            return Color.black
        case "light":
            return Color.white
        default:
            return Color(.systemBackground)
        }
    }
    
    // MARK: - Caching for Page Calculation
    @State private var lastCalculationParams: (Double, Double, Double, ReadingMode, Double) = (0, 0, 0, .scroll, 0)
    @State private var lastCalculationResult: [String] = []
    
    private var textColor: Color {
        switch readerTheme {
        case "sepia":
            return Color(red: 0.23, green: 0.16, blue: 0.08)
        case "dark":
            return Color.white
        default:
            return Color.primary
        }
    }
    
    private var customFont: Font {
        let size = fontSize
        switch fontFamily {
        case "serif":
            return .system(size: size, design: .serif)
        case "monospace":
            return .system(size: size, design: .monospaced)
        default:
            return .system(size: size, design: .rounded)
        }
    }
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Основной контент
                mainContent(with: geometry.size)
                    .background(backgroundColor)
                    // Тап-зоны как в eBoox
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        handleTap(location: location, width: geometry.size.width, height: geometry.size.height)
                    }
                
                // Оверлей загрузки
                if isLoading {
                    ProgressView("Загрузка...")
                        .progressViewStyle(.circular)
                        .tint(textColor)
                        .controlSize(.large)
                        .padding()
                        .background(.ultraThinMaterial)
                        .cornerRadius(12)
                        .shadow(radius: 10)
                }
            }
            // Скрываем NavigationBar для иммерсивного чтения
            .navigationBarHidden(true)
            .toolbar(.hidden, for: .navigationBar)
            .animation(.easeInOut(duration: 0.2), value: showControls)
            // Используем .task для автоматической отмены при выходе
            .task {
                await loadContentAsync()
            }
            // Пересчет страниц при изменении параметров
            .task(id: fontSize) {
                if readingMode == .page && !isLoading {
                    await recalculatePages(with: geometry.size.width)
                }
            }
            .task(id: readingMode) {
                if readingMode == .page && !isLoading {
                    await recalculatePages(with: geometry.size.width)
                }
            }
            .task(id: lineSpacing) {
                if readingMode == .page && !isLoading {
                    await recalculatePages(with: geometry.size.width)
                }
            }
            .task(id: pageHeight) {
                if readingMode == .page && !isLoading {
                    await recalculatePages(with: geometry.size.width)
                }
            }
            // Панель управления (появляется по тапу)
            .overlay(alignment: .top) {
                if showControls {
                    controlPanel
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            // Навигационная панель внизу для режима страниц
            .overlay(alignment: .bottom) {
                if showControls && readingMode == .page {
                    pageNavigationPanel
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            // Сохранение прогресса при закрытии
            .onDisappear {
                calculationTask?.cancel()
                if readingMode == .page {
                    savePageProgress()
                }
            }
        }
    }
    
    // MARK: - Control Panel
    private var controlPanel: some View {
        HStack(spacing: 20) {
            Button("Закрыть") {
                dismiss()
            }
            .font(.headline)
            
            Spacer()
            
            Picker("Режим", selection: $readingMode) {
                ForEach(ReadingMode.allCases, id: \.self) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            
            Button(action: { showSettings = true }) {
                Image(systemName: "textformat.size")
                    .font(.title2)
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .cornerRadius(12)
        .shadow(radius: 10)
        .padding(.horizontal)
        .padding(.top, 8)
    }
    
    // MARK: - Page Navigation Panel
    private var pageNavigationPanel: some View {
        HStack(spacing: 20) {
            Button(action: {
                if currentPage > 0 {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        currentPage -= 1
                    }
                    savePageProgress()
                }
            }) {
                Image(systemName: "chevron.left")
                    .font(.title2)
                    .foregroundColor(currentPage > 0 ? textColor : .gray)
            }
            .disabled(currentPage == 0)
            
            Text("\(currentPage + 1) / \(totalPages)")
                .font(.headline)
                .monospacedDigit()
                .foregroundColor(textColor)
            
            Button(action: {
                if currentPage < totalPages - 1 {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        currentPage += 1
                    }
                    savePageProgress()
                }
            }) {
                Image(systemName: "chevron.right")
                    .font(.title2)
                    .foregroundColor(currentPage < totalPages - 1 ? textColor : .gray)
            }
            .disabled(currentPage >= totalPages - 1)
        }
        .padding()
        .background(.ultraThinMaterial)
        .cornerRadius(12)
        .shadow(radius: 10)
        .padding(.horizontal)
        .padding(.bottom, 8)
    }
    
    // MARK: - Main Content
    @ViewBuilder
    private func mainContent(with size: CGSize) -> some View {
        if let content = bookContent {
            if readingMode == .scroll {
                readerScrollView(content: content)
            } else {
                readerPageView(screenWidth: size.width)
            }
        } else if !isLoading {
            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.largeTitle)
                    .foregroundColor(.secondary)
                Text("Не удалось загрузить содержимое книги")
                    .font(.headline)
                Text("Возможно, файл поврежден или имеет неподдерживаемую структуру")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                Button("Закрыть") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
        } else {
            EmptyView()
        }
    }
    
    @ViewBuilder
    private func readerScrollView(content: BookContent) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: CGFloat(lineSpacing)) {
                    ForEach(Array(content.paragraphs.enumerated()), id: \.offset) { index, paragraph in
                        paragraphView(text: paragraph, index: index)
                    }
                }
                .padding(.vertical)
            }
            .onAppear {
                let savedPosition = bookManager.getProgress(for: book.id)
                if savedPosition > 0 {
                    // Используем asyncAfter для плавной прокрутки
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        withAnimation(.easeInOut(duration: 0.5)) {
                            proxy.scrollTo(savedPosition, anchor: .top)
                        }
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private func readerPageView(screenWidth: CGFloat) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: CGFloat(lineSpacing)) {
                    if currentPage < calculatedPages.count {
                        Text(calculatedPages[currentPage])
                            .font(customFont)
                            .foregroundStyle(textColor)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .transition(.opacity.combined(with: .move(edge: .trailing)))
                    }
                }
                .padding()
                .frame(minHeight: CGFloat(pageHeight))
            }
            .frame(height: CGFloat(pageHeight))
            .scrollDisabled(true) // Отключаем скролл, используем кнопки
        }
    }
    
    @ViewBuilder
    private func paragraphView(text: String, index: Int) -> some View {
        Text(text)
            .font(customFont)
            .foregroundStyle(textColor)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
            .padding(.vertical, 4)
            .textSelection(.enabled)
            .id(index)
            .onDisappear {
                // Сохраняем прогресс только когда абзац исчезает сверху (прокрутка вниз)
                if index > book.lastReadPosition {
                    bookManager.saveProgress(for: book.id, position: index)
                }
            }
    }
    
    private var totalPages: Int {
        calculatedPages.count
    }
    
    // MARK: - Tap Zone Logic (eBoox style)
    private func handleTap(location: CGPoint, width: CGFloat, height: CGFloat) {
        let leftZone = width * 0.3
        let rightZone = width * 0.7
        let topZone = height * 0.15
        let bottomZone = height * 0.85
        
        // Верхняя зона - закрыть/открыть меню
        if location.y < topZone {
            withAnimation(.easeInOut(duration: 0.2)) {
                showControls.toggle()
            }
            return
        }
        
        // Если меню скрыто, обрабатываем навигацию
        if !showControls {
            if location.x < leftZone {
                // Назад
                if readingMode == .page && currentPage > 0 {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        currentPage -= 1
                    }
                    savePageProgress()
                }
            } else if location.x > rightZone {
                // Вперед
                if readingMode == .page && currentPage < totalPages - 1 {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        currentPage += 1
                    }
                    savePageProgress()
                }
            } else {
                // Центр - показать меню
                withAnimation(.easeInOut(duration: 0.2)) {
                    showControls = true
                }
            }
        } else {
            // Если меню видно, скрываем его по тапу в центре
            if location.x > leftZone && location.x < rightZone && location.y > topZone && location.y < bottomZone {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showControls = false
                }
            }
        }
    }
    
    // MARK: - Async Loading
    private func loadContentAsync() async {
        isLoading = true
        // Эмуляция тяжелой работы в фоне с проверкой отмены
        if Task.isCancelled { return }
        
        if let content = bookManager.loadContent(for: book) {
            if Task.isCancelled { return }
            await MainActor.run {
                self.bookContent = content
                self.isLoading = false
            }
        } else {
            await MainActor.run {
                self.isLoading = false
            }
        }
    }
    
    // MARK: - Page Calculation with Task Cancellation
    private func recalculatePages(with screenWidth: CGFloat) async {
        // Отменяем предыдущую задачу
        calculationTask?.cancel()
        
        guard let content = bookContent else { return }
        
        // Проверяем кэш
        let currentParams = (Double(fontSize), lineSpacing, pageHeight, readingMode, Double(screenWidth))
        if currentParams == lastCalculationParams && !lastCalculationResult.isEmpty {
            calculatedPages = lastCalculationResult
            return
        }
        
        // Создаем новую задачу
        calculationTask = Task {
            let font: UIFont
            if self.fontFamily == "serif" {
                font = UIFont.systemFont(ofSize: CGFloat(self.fontSize), weight: .regular)
            } else if self.fontFamily == "monospace" {
                font = UIFont.monospacedSystemFont(ofSize: CGFloat(self.fontSize), weight: .regular)
            } else {
                font = UIFont.systemFont(ofSize: CGFloat(self.fontSize), weight: .regular)
            }
            
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.lineSpacing = CGFloat(self.lineSpacing)
            paragraphStyle.lineBreakMode = .byWordWrapping
            
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .paragraphStyle: paragraphStyle
            ]
            
            let availableWidth = screenWidth - 32
            let availableHeight = CGFloat(self.pageHeight) - 32
            
            var pages: [String] = []
            var currentPageText = ""
            
            for (index, paragraph) in content.paragraphs.enumerated() {
                // Проверяем отмену задачи
                if Task.isCancelled { return }
                
                let textToMeasure = currentPageText.isEmpty ? paragraph : (currentPageText + "\n\n" + paragraph)
                let attributedString = NSAttributedString(string: textToMeasure, attributes: attributes)
                let size = attributedString.boundingRect(
                    with: CGSize(width: availableWidth, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    context: nil
                )
                
                if size.height <= availableHeight {
                    currentPageText = textToMeasure
                } else {
                    if currentPageText.isEmpty {
                        pages.append(paragraph)
                    } else {
                        pages.append(currentPageText)
                        currentPageText = paragraph
                    }
                }
                
                // Прогресс для больших книг
                if index % 50 == 0 {
                    try? await Task.sleep(nanoseconds: 100_000) // 0.1ms пауза
                }
            }
            
            if !currentPageText.isEmpty {
                pages.append(currentPageText)
            }
            
            // Обновляем UI только если задача не отменена
            if !Task.isCancelled {
                await MainActor.run {
                    self.calculatedPages = pages
                    self.lastCalculationResult = pages
                    self.lastCalculationParams = currentParams
                    self.currentPage = min(self.currentPage, pages.count > 0 ? pages.count - 1 : 0)
                    self.savePageProgress()
                }
            }
        }
    }
    
    private func savePageProgress() {
        if calculatedPages.count > 0 {
            bookManager.saveProgress(for: book.id, position: currentPage)
        }
    }
}

// MARK: - Reader Settings View
struct ReaderSettingsView: View {
    @Binding var fontSize: CGFloat
    @Binding var fontFamily: String
    @Binding var lineSpacing: Double
    @Binding var savedFontSize: Double
    @Binding var pageHeight: Double
    @Binding var readingMode: ReadingMode
    @AppStorage("readerTheme") private var readerTheme: String = "system"
    
    var body: some View {
        Form {
            Section("Тема") {
                Picker("Тема", selection: $readerTheme) {
                    Text("Системная").tag("system")
                    Text("Светлая").tag("light")
                    Text("Тёмная").tag("dark")
                    Text("Сепия").tag("sepia")
                }
                .pickerStyle(.segmented)
            }

            Section("Размер шрифта") {
                HStack {
                    Text("A")
                    Slider(value: $fontSize, in: 12...24, step: 1)
                    Text("A")
                        .font(.system(size: 20))
                }
                Text("Текущий размер: \(Int(fontSize))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            
            Section("Шрифт") {
                Picker("Шрифт", selection: $fontFamily) {
                    Text("Системный").tag("system")
                    Text("Serif").tag("serif")
                    Text("Monospace").tag("monospace")
                }
                .pickerStyle(.segmented)
            }
            
            Section("Междустрочный интервал") {
                HStack {
                    Text("1.0")
                    Slider(value: $lineSpacing, in: 3...12, step: 1)
                    Text("1.5")
                }
                Text("Текущий: \(String(format: "%.1f", lineSpacing / 10))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            
            Section("Режим чтения") {
                Picker("Режим", selection: $readingMode) {
                    ForEach(ReadingMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                
                if readingMode == .page {
                    Stepper("Высота страницы: \(Int(pageHeight))px", value: $pageHeight, in: 600...1000, step: 50)
                }
            }
            
            Section("Превью") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Это пример текста для чтения. Хорошая читаемость важна для комфортного восприятия.")
                        .font(.system(size: fontSize, design: fontFamily == "serif" ? .serif : fontFamily == "monospace" ? .monospaced : .rounded))
                        .lineSpacing(lineSpacing)
                    Text("Lorem ipsum dolor sit amet, consectetur adipiscing elit.")
                        .font(.system(size: fontSize, design: fontFamily == "serif" ? .serif : fontFamily == "monospace" ? .monospaced : .rounded))
                        .lineSpacing(lineSpacing)
                        .foregroundStyle(.secondary)
                }
                .padding()
                .background(Color(.systemBackground))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color(.separator), lineWidth: 1)
                )
            }
        }
    }
}

// MARK: - Preview
#Preview {
    NavigationStack {
        ReaderView(
            book: Book(title: "Пример", author: "Автор", fileName: "example.fb2"),
            bookManager: BookManager()
        )
    }
}
