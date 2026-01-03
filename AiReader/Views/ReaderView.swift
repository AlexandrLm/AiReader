//
//  ReaderView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/02.
//

import SwiftUI

// MARK: - Reader View (Modern Immersive)
struct ReaderView: View {
    let book: Book
    @ObservedObject var bookManager: BookManager
    @Environment(\.dismiss) private var dismiss
    
    // Core Data
    @State private var bookContent: BookContent?
    @State private var calculatedPages: [BookPage] = []
    
    // UI State
    @State private var showSettings = false
    @State private var isLoading = true
    @State private var currentPage: Int = 0
    @State private var isInterfaceHidden = false // Для режима погружения
    
    // Settings Storage
    @AppStorage("readerFontSize") private var fontSize: Double = 18
    @AppStorage("readerThemeName") private var themeName: String = "paper" // system, white, paper, dark
    @AppStorage("readerMode") private var readingMode: ReadingMode = .scroll
    
    // Derived
    private var theme: ReaderTheme {
        ReaderTheme(rawValue: themeName) ?? .paper
    }
    
    private var customFont: Font {
        .system(size: fontSize, weight: .regular, design: .serif) // Serif для чтения
    }
    
    var body: some View {
        ZStack {
            // Фон темы
            theme.backgroundColor.ignoresSafeArea()
            
            // Контент
            if isLoading {
                ProgressView()
                    .tint(theme.textColor)
                    .scaleEffect(1.5)
            } else if let content = bookContent {
                if readingMode == .scroll {
                    ScrollViewReader { proxy in
                        ScrollView(showsIndicators: false) {
                            LazyVStack(alignment: .leading, spacing: 8) {
                                ForEach(Array(content.paragraphs.enumerated()), id: \.offset) { index, paragraph in
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(paragraph.content)
                                            .font(paragraph.type == .header ?
                                                  customFont.weight(.bold).size(fontSize * 1.3) :
                                                  paragraph.type == .subtitle ?
                                                  customFont.weight(.medium).size(fontSize * 1.1) :
                                                  customFont)
                                            .foregroundColor(paragraph.type == .header ? theme.textColor.opacity(0.9) : theme.textColor)
                                            .lineSpacing(paragraph.type == .text ? 6 : 2)
                                            .padding(.horizontal, 24)
                                            .padding(.vertical, paragraph.type == .header ? 8 : 4)
                                    }
                                    .id(index)
                                    .onAppear {
                                        let currentProgress = bookManager.getProgress(for: book.id)
                                        if index > currentProgress {
                                            bookManager.saveProgress(for: book.id, position: index)
                                        }
                                    }
                                }
                            }
                            .padding(.top, 60)
                            .padding(.bottom, 60)
                        }
                        .onAppear {
                            let savedPos = bookManager.getProgress(for: book.id)
                            if savedPos > 0 {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                    withAnimation(.easeInOut(duration: 0.5)) {
                                        proxy.scrollTo(savedPos, anchor: .top)
                                    }
                                }
                            }
                        }
                    }
                } else {
                    // Page Mode with GeometryReader for responsive sizing
                    GeometryReader { geometry in
                        TabView(selection: $currentPage) {
                            ForEach(0..<calculatedPages.count, id: \.self) { index in
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(calculatedPages[index].paragraphs) { paragraph in
                                        Text(paragraph.content)
                                            .font(paragraph.type == .header ?
                                                  customFont.weight(.bold).size(fontSize * 1.3) :
                                                  paragraph.type == .subtitle ?
                                                  customFont.weight(.medium).size(fontSize * 1.1) :
                                                  customFont)
                                            .foregroundColor(paragraph.type == .header ? theme.textColor.opacity(0.9) : theme.textColor)
                                            .lineSpacing(paragraph.type == .text ? 6 : 2)
                                            .padding(.horizontal, 24)
                                            .padding(.vertical, paragraph.type == .header ? 8 : 4)
                                    }
                                    Spacer()
                                }
                                .padding(.top, 60)
                                .padding(.bottom, 50)
                                .tag(index)
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: .never))
                        .animation(.linear(duration: 0.2), value: currentPage)
                        .onAppear {
                            // Пересчитываем страницы при изменении размера
                            Task {
                                await recalculatePages(with: geometry.size)
                            }
                        }
                        .onChange(of: geometry.size) { newSize in
                            Task {
                                await recalculatePages(with: newSize)
                            }
                        }
                    }
                }
            }
            
            // Интерфейс (скрывается при isInterfaceHidden)
            if !isInterfaceHidden {
                // Верхняя панель
                VStack {
                    HStack {
                        Button {
                            dismiss()
                        } label: {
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
                        
                        Spacer()
                        
                        Button {
                            showSettings.toggle()
                        } label: {
                            Image(systemName: "textformat.size")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(theme.textColor)
                                .padding(12)
                                .background(.ultraThinMaterial)
                                .clipShape(Circle())
                        }
                    }
                    .padding()
                    .padding(.top, 10)
                    Spacer()
                }
                
                // Нижняя панель (только в режиме страниц)
                if readingMode == .page && !calculatedPages.isEmpty {
                    VStack {
                        Spacer()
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
            
            // Тап-зона для скрытия/показа интерфейса
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation { isInterfaceHidden.toggle() }
                }
        }
        .navigationBarHidden(true)
        .statusBar(hidden: !isInterfaceHidden)
        .task {
            await loadBook()
        }
        .sheet(isPresented: $showSettings) {
            ModernReaderSettingsView(
                themeName: $themeName,
                fontSize: $fontSize,
                readingMode: $readingMode
            )
            .presentationDetents([.height(250)])
            .presentationDragIndicator(.visible)
        }
        .onChange(of: fontSize) {
            Task { await recalculatePages() }
        }
        .onChange(of: readingMode) {
            Task {
                if readingMode == .page && !calculatedPages.isEmpty {
                    bookManager.saveProgress(for: book.id, position: currentPage)
                }
                await recalculatePages()
            }
        }
        .onChange(of: currentPage) {
            if readingMode == .page {
                bookManager.saveProgress(for: book.id, position: currentPage)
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
            await recalculatePages()
            
            // Восстановление позиции
            let savedPos = bookManager.getProgress(for: book.id)
            if readingMode == .page {
                await MainActor.run { currentPage = min(savedPos, calculatedPages.count - 1) }
            }
        }
    }
    
    func recalculatePages(with size: CGSize? = nil) async {
        guard readingMode == .page, let content = bookContent else { return }
        
        // Используем GeometryReader размер или стандартные значения
        let width: CGFloat = size?.width ?? 390.0
        let height: CGFloat = size?.height ?? 844.0
        
        // Учитываем отступы при расчете доступного пространства
        let availableWidth = width - 48 // horizontal padding
        let availableHeight = height - 110 // top + bottom padding
        
        var pages: [BookPage] = []
        var currentPageParagraphs: [Paragraph] = []
        var currentHeight: CGFloat = 0
        
        for paragraph in content.paragraphs {
            // Рассчитываем высоту параграфа
            let paragraphHeight: CGFloat
            switch paragraph.type {
            case .header:
                paragraphHeight = fontSize * 1.3 * 1.2 // заголовок + межстрочный интервал
            case .subtitle:
                paragraphHeight = fontSize * 1.1 * 1.2
            default:
                paragraphHeight = fontSize * 1.2 // обычная строка
            }
            
            // Добавляем отступы
            let totalHeight = paragraphHeight + (paragraph.type == .header ? 16 : 8)
            
            if currentHeight + totalHeight <= availableHeight {
                currentPageParagraphs.append(paragraph)
                currentHeight += totalHeight
            } else {
                if !currentPageParagraphs.isEmpty {
                    pages.append(BookPage(paragraphs: currentPageParagraphs))
                }
                currentPageParagraphs = [paragraph]
                currentHeight = totalHeight
            }
        }
        
        if !currentPageParagraphs.isEmpty {
            pages.append(BookPage(paragraphs: currentPageParagraphs))
        }
        
        await MainActor.run {
            self.calculatedPages = pages.isEmpty ? [BookPage(paragraphs: [Paragraph(type: .text, content: " ")])] : pages
        }
    }
}

// MARK: - Modern Settings Sheet
struct ModernReaderSettingsView: View {
    @Binding var themeName: String
    @Binding var fontSize: Double
    @Binding var readingMode: ReadingMode
    
    var body: some View {
        VStack(spacing: 25) {
            Text("Настройки чтения")
                .font(.headline)
                .padding(.top)
            
            // Размер текста
            HStack(spacing: 20) {
                Image(systemName: "textformat.size.smaller")
                Slider(value: $fontSize, in: 12...32, step: 1)
                    .tint(.blue)
                Image(systemName: "textformat.size.larger")
            }
            .padding(.horizontal)
            
            // Темы
            HStack(spacing: 15) {
                ForEach(ReaderTheme.allCases) { item in
                    VStack {
                        Circle()
                            .fill(item.backgroundColor)
                            .frame(width: 50, height: 50)
                            .overlay(
                                Circle().stroke(Color.gray.opacity(0.3), lineWidth: 1)
                            )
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
            
            // Режим чтения
            Picker("Режим", selection: $readingMode) {
                Text("Скролл").tag(ReadingMode.scroll)
                Text("Страницы").tag(ReadingMode.page)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            
            Spacer()
        }
        .padding()
        .background(Color(uiColor: .systemBackground))
    }
}

// MARK: - Page Model
struct BookPage: Identifiable {
    var id = UUID()
    var paragraphs: [Paragraph]
}

// MARK: - Enums
enum ReadingMode: String, CaseIterable {
    case scroll = "Скролл"
    case page = "Страницы"
}

// MARK: - Preview
#Preview {
    NavigationStack {
        ReaderView(
            book: Book(title: "Пример книги", author: "Автор", fileName: "example.fb2"),
            bookManager: BookManager()
        )
    }
}
