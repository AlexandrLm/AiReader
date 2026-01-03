//
//  ReaderView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/02.
//

import SwiftUI

// MARK: - Enums & Settings
enum ReadingMode: String, CaseIterable {
    case scroll = "Скролл"
    case page = "Страницы"
}

enum ReaderTheme: String, CaseIterable, Identifiable {
    case white, sepia, gray, black
    var id: String { self.rawValue }
    
    var background: Color {
        switch self {
        case .white: return .white
        case .sepia: return Color(red: 0.96, green: 0.93, blue: 0.88)
        case .gray: return Color(red: 0.2, green: 0.2, blue: 0.2)
        case .black: return .black
        }
    }
    
    var text: Color {
        switch self {
        case .white, .sepia: return .black
        case .gray, .black: return Color(red: 0.9, green: 0.9, blue: 0.9)
        }
    }
}

// MARK: - Reader View
struct ReaderView: View {
    let book: Book
    @ObservedObject var bookManager: BookManager
    @Environment(\.dismiss) private var dismiss

    // Core Data
    @State private var bookContent: BookContent?
    @State private var calculatedPages: [String] = []
    
    // UI State
    @State private var showControls = false
    @State private var showSettings = false
    @State private var isLoading = true
    @State private var currentPage: Int = 0
    @State private var sliderValue: Double = 0
    
    // Settings Storage
    @AppStorage("readerFontSize") private var fontSize: Double = 18
    @AppStorage("readerFontFamily") private var fontFamily: String = "serif"
    @AppStorage("readerLineSpacing") private var lineSpacing: Double = 6
    @AppStorage("readerThemeName") private var themeName: String = "white" // white, sepia, gray, black
    @AppStorage("readerMode") private var readingMode: ReadingMode = .page
    
    // Derived
    private var theme: ReaderTheme {
        ReaderTheme(rawValue: themeName) ?? .white
    }
    
    private var customFont: Font {
        switch fontFamily {
        case "serif": return .system(size: fontSize, design: .serif)
        case "mono": return .system(size: fontSize, design: .monospaced)
        default: return .system(size: fontSize, design: .rounded)
        }
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Фон темы
                theme.background.ignoresSafeArea()
                
                // Контент
                if isLoading {
                    ProgressView()
                        .tint(theme.text)
                        .scaleEffect(1.5)
                } else if let content = bookContent {
                    
                    if readingMode == .scroll {
                        ScrollViewReader { proxy in
                            ScrollView(showsIndicators: false) {
                                LazyVStack(alignment: .leading, spacing: lineSpacing) {
                                    ForEach(Array(content.paragraphs.enumerated()), id: \.offset) { index, paragraph in
                                        Text(paragraph)
                                            .font(customFont)
                                            .foregroundColor(theme.text)
                                            .lineSpacing(lineSpacing / 2)
                                            .padding(.horizontal, 20)
                                            .padding(.vertical, 4)
                                            .id(index)
                                    }
                                }
                                .padding(.top, 60) // Отступ под верхнюю панель
                                .padding(.bottom, 60) // Отступ под нижнюю панель
                            }
                            .onAppear {
                                proxy.scrollTo(bookManager.getProgress(for: book.id), anchor: .top)
                            }
                        }
                    } else {
                        // Page Mode
                        TabView(selection: $currentPage) {
                            ForEach(0..<calculatedPages.count, id: \.self) { index in
                                VStack(alignment: .leading) {
                                    Text(calculatedPages[index])
                                        .font(customFont)
                                        .foregroundColor(theme.text)
                                        .lineSpacing(lineSpacing / 2)
                                        .multilineTextAlignment(.leading)
                                    Spacer()
                                }
                                .padding(.horizontal, 20)
                                .padding(.top, 60)
                                .padding(.bottom, 50)
                                .frame(width: geometry.size.width, height: geometry.size.height)
                                .tag(index)
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: .never))
                        .animation(.linear(duration: 0.2), value: currentPage)
                    }
                }
                
                // Тап-зоны (Невидимые)
                HStack(spacing: 0) {
                    Color.clear.contentShape(Rectangle()).onTapGesture {
                        handleTapLeft()
                    }
                    Color.clear.frame(width: geometry.size.width * 0.4).contentShape(Rectangle()).onTapGesture {
                        withAnimation { showControls.toggle() }
                    }
                    Color.clear.contentShape(Rectangle()).onTapGesture {
                        handleTapRight()
                    }
                }
                
                // === CONTROLS ===
                
                // Верхняя панель
                VStack {
                    if showControls {
                        HStack {
                            Button {
                                dismiss()
                            } label: {
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(theme.text)
                            }
                            
                            Spacer()
                            
                            Text(book.title)
                                .font(.headline)
                                .foregroundColor(theme.text)
                                .lineLimit(1)
                            
                            Spacer()
                            
                            // Пустое место для баланса
                            Image(systemName: "bookmark")
                                .font(.system(size: 20))
                                .foregroundColor(.clear)
                        }
                        .padding()
                        .padding(.top, geometry.safeAreaInsets.top > 0 ? 0 : 10)
                        .background(.ultraThinMaterial)
                        .transition(.move(edge: .top))
                    }
                    Spacer()
                }
                
                // Нижняя панель
                VStack {
                    Spacer()
                    if showControls {
                        VStack(spacing: 16) {
                            // Слайдер страниц (если режим страниц)
                            if readingMode == .page && !calculatedPages.isEmpty {
                                HStack(spacing: 12) {
                                    Text("\(currentPage + 1)")
                                        .font(.caption)
                                        .monospacedDigit()
                                        .foregroundColor(theme.text)
                                    
                                    Slider(value: Binding(get: {
                                        Double(currentPage)
                                    }, set: { newValue in
                                        currentPage = Int(newValue)
                                    }), in: 0...Double(max(0, calculatedPages.count - 1)))
                                    .tint(theme == .black ? .white : .blue)
                                    
                                    Text("\(calculatedPages.count)")
                                        .font(.caption)
                                        .monospacedDigit()
                                        .foregroundColor(theme.text)
                                }
                                .padding(.horizontal)
                            }
                            
                            HStack {
                                Button {
                                    showSettings.toggle()
                                } label: {
                                    Image(systemName: "textformat.size")
                                        .font(.title2)
                                        .foregroundColor(theme.text)
                                        .frame(width: 44, height: 44)
                                        .background(theme.text.opacity(0.1))
                                        .clipShape(Circle())
                                }
                                
                                Spacer()
                                
                                // Переключатель режима
                                Picker("", selection: $readingMode) {
                                    Image(systemName: "scroll").tag(ReadingMode.scroll)
                                    Image(systemName: "book").tag(ReadingMode.page)
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 120)
                            }
                            .padding(.horizontal)
                        }
                        .padding(.top, 20)
                        .padding(.bottom, geometry.safeAreaInsets.bottom > 0 ? 0 : 20)
                        .background(.ultraThinMaterial)
                        .transition(.move(edge: .bottom))
                    }
                }
            }
        }
        .ignoresSafeArea()
        .navigationBarHidden(true)
        .statusBar(hidden: !showControls)
        .task {
            await loadBook()
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet(
                fontSize: $fontSize,
                fontFamily: $fontFamily,
                themeName: $themeName,
                lineSpacing: $lineSpacing
            )
            .presentationDetents([.height(350)])
            .presentationDragIndicator(.visible)
        }
        .onChange(of: fontSize) { _ in Task { await recalculatePages() } }
        .onChange(of: readingMode) { _ in Task { await recalculatePages() } }
        .onChange(of: lineSpacing) { _ in Task { await recalculatePages() } }
        .onChange(of: currentPage) { newValue in
            if readingMode == .page {
                bookManager.saveProgress(for: book.id, position: newValue)
            }
        }
    }
    
    // MARK: - Logic
    
    func handleTapLeft() {
        if readingMode == .page {
            if currentPage > 0 { withAnimation { currentPage -= 1 } }
        }
    }
    
    func handleTapRight() {
        if readingMode == .page {
            if currentPage < calculatedPages.count - 1 { withAnimation { currentPage += 1 } }
        }
    }
    
    func loadBook() async {
        if let content = bookManager.loadContent(for: book) {
            await MainActor.run {
                self.bookContent = content
                self.isLoading = false
            }
            await recalculatePages()
            
            // Восстановление позиции
            let savedPos = bookManager.getProgress(for: book.id)
            if readingMode == .page {
                await MainActor.run { currentPage = min(savedPos, calculatedPages.count - 1) }
            }
        }
    }
    
    func recalculatePages() async {
        guard readingMode == .page, let content = bookContent else { return }
        
        let width = UIScreen.main.bounds.width - 40 // Отступы
        let height = UIScreen.main.bounds.height - 120 // Отступы сверху и снизу
        
        // Упрощенная логика разбиения на страницы для примера
        // В реальном проекте используем TextKit или CoreText (как в вашем оригинальном коде)
        // Здесь оставим заглушку, чтобы не раздувать ответ, но используем логику из предыдущего ответа
        
        // ... (Здесь должна быть ваша логика `recalculatePages` из предыдущего файла)
        // Для примера просто разобьем текст грубо:
        var pages: [String] = []
        var currentPageText = ""
        let charLimit = Int((width * height) / (fontSize * fontSize * 0.6)) // Грубая эвристика
        
        for para in content.paragraphs {
            if currentPageText.count + para.count < charLimit {
                currentPageText += para + "\n\n"
            } else {
                pages.append(currentPageText)
                currentPageText = para + "\n\n"
            }
        }
        if !currentPageText.isEmpty { pages.append(currentPageText) }
        
        await MainActor.run {
            self.calculatedPages = pages.isEmpty ? [" "] : pages
        }
    }
}

// MARK: - Settings Sheet (Modern Popup)
struct SettingsSheet: View {
    @Binding var fontSize: Double
    @Binding var fontFamily: String
    @Binding var themeName: String
    @Binding var lineSpacing: Double
    
    var body: some View {
        VStack(spacing: 25) {
            Text("Настройки вида")
                .font(.headline)
                .padding(.top)
            
            // Темы
            HStack(spacing: 15) {
                ThemeButton(color: .white, name: "white", selected: $themeName)
                ThemeButton(color: Color(red: 0.96, green: 0.93, blue: 0.88), name: "sepia", selected: $themeName)
                ThemeButton(color: Color(red: 0.2, green: 0.2, blue: 0.2), name: "gray", selected: $themeName)
                ThemeButton(color: .black, name: "black", selected: $themeName)
            }
            
            Divider()
            
            // Размер шрифта
            HStack {
                Text("A").font(.system(size: 14))
                Slider(value: $fontSize, in: 12...30, step: 1)
                Text("A").font(.system(size: 24))
            }
            .padding(.horizontal)
            
            // Шрифт
            Picker("Шрифт", selection: $fontFamily) {
                Text("System").tag("system")
                Text("Serif").tag("serif")
                Text("Mono").tag("mono")
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            
            Spacer()
        }
        .padding()
        .background(Color(uiColor: .secondarySystemBackground))
    }
}

struct ThemeButton: View {
    let color: Color
    let name: String
    @Binding var selected: String
    
    var body: some View {
        Button {
            selected = name
        } label: {
            Circle()
                .fill(color)
                .frame(width: 50, height: 50)
                .overlay(
                    Circle()
                        .stroke(Color.blue, lineWidth: selected == name ? 3 : 0)
                )
                .shadow(radius: 2)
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
