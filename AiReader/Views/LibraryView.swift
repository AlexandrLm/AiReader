//
//  LibraryView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/02.
//

import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @StateObject private var bookManager = BookManager()
    @State private var showFileImporter = false
    @State private var selectedBook: Book?
    @State private var searchText = ""
    
    // Сетка: адаптивная, минимум 100pt шириной
    let columns = [
        GridItem(.adaptive(minimum: 100, maximum: 160), spacing: 20, alignment: .top)
    ]
    
    var filteredBooks: [Book] {
        if searchText.isEmpty {
            return bookManager.books
        } else {
            return bookManager.books.filter { $0.title.localizedCaseInsensitiveContains(searchText) || $0.author.localizedCaseInsensitiveContains(searchText) }
        }
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                // Фон всего приложения (легкий серый)
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea()
                
                if bookManager.isLoading {
                    ProgressView("Загрузка библиотеки...")
                } else if bookManager.books.isEmpty {
                    emptyLibraryView
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 25) {
                            ForEach(filteredBooks) { book in
                                BookCard(book: book, bookManager: bookManager) {
                                    selectedBook = book
                                }
                                .contextMenu {
                                    Button(role: .destructive) {
                                        bookManager.deleteBook(book)
                                    } label: {
                                        Label("Удалить", systemImage: "trash")
                                    }
                                }
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("Библиотека")
            .searchable(text: $searchText, prompt: "Поиск книг")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showFileImporter = true }) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 24))
                            .symbolRenderingMode(.hierarchical)
                    }
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [UTType.item],
                allowsMultipleSelection: false
            ) { result in
                handleFileImport(result)
            }
            .fullScreenCover(item: $selectedBook) { book in
                NavigationStack {
                    ReaderView(book: book, bookManager: bookManager)
                }
            }
            .alert("Ошибка", isPresented: .constant(bookManager.errorMessage != nil), actions: {
                Button("OK") { bookManager.errorMessage = nil }
            }, message: {
                Text(bookManager.errorMessage ?? "")
            })
        }
    }
    
    // MARK: - Empty State
    private var emptyLibraryView: some View {
        VStack(spacing: 20) {
            Image(systemName: "books.vertical")
                .font(.system(size: 70))
                .foregroundStyle(.tertiary)
            
            Text("Полка пуста")
                .font(.title2)
                .fontWeight(.bold)
            
            Text("Добавьте файлы .fb2, чтобы начать чтение")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            
            Button(action: { showFileImporter = true }) {
                Text("Добавить книгу")
                    .fontWeight(.semibold)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(20)
            }
            .padding(.top, 10)
        }
    }
    
    // MARK: - Handlers
    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            if let url = urls.first {
                _ = bookManager.importBook(from: url)
            }
        case .failure(let error):
            bookManager.errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Book Card View (Modern Style)
struct BookCard: View {
    let book: Book
    @ObservedObject var bookManager: BookManager
    let action: () -> Void
    
    @State private var coverImage: UIImage?
    
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                // Обложка с тенью
                ZStack(alignment: .bottom) {
                    if let coverImage = coverImage {
                        Image(uiImage: coverImage)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(height: 180) // Фиксированная высота для выравнивания
                            .clipped()
                    } else {
                        ZStack {
                            Color.white
                            Image(systemName: "book.closed")
                                .font(.largeTitle)
                                .foregroundStyle(.gray.opacity(0.3))
                        }
                        .frame(height: 180)
                    }
                    
                    // Градиент внизу обложки для прогресса
                    LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .bottom, endPoint: .center)
                        .frame(height: 40)
                    
                    // Полоса прогресса
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle()
                                .fill(Color.white.opacity(0.3))
                                .frame(height: 3)
                            
                            Rectangle()
                                .fill(Color.blue)
                                .frame(width: geo.size.width * calculateProgress(), height: 3)
                        }
                    }
                    .frame(height: 3)
                    .padding(.bottom, 0)
                }
                .cornerRadius(8)
                .shadow(color: .black.opacity(0.15), radius: 5, x: 0, y: 3)
                
                // Текст
                VStack(alignment: .leading, spacing: 4) {
                    Text(book.title)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(2)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true) // Чтобы текст не обрезался странно
                    
                    Text(book.author)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .onAppear {
            if coverImage == nil {
                Task {
                    let image = bookManager.loadCover(for: book)
                    await MainActor.run { self.coverImage = image }
                }
            }
        }
    }
    
    private func calculateProgress() -> Double {
        // Здесь нужна реальная логика общего количества абзацев,
        // пока сделаем эмуляцию, если нет точных данных о длине книги
        // В реальном приложении это нужно хранить в модели Book
        return book.lastReadPosition > 0 ? 0.1 : 0.0 // Заглушка, нужно хранить totalParagraphs
    }
}

// MARK: - Preview
#Preview {
    LibraryView()
}