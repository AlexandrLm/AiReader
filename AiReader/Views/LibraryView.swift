//
//  LibraryView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/02.
//

import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct LibraryView: View {
    @StateObject private var bookManager = BookManager()
    @State private var showFileImporter = false
    @State private var selectedBook: Book?
    @State private var searchText = ""
    
    // Адаптивная сетка: 2 колонки на iPhone, больше на iPad
    let columns = [
        GridItem(.adaptive(minimum: 160), spacing: 20)
    ]
    
    // Книги для продолжения чтения (с недавней датой)
    var recentlyReadBooks: [Book] {
        bookManager.books
            .filter { $0.lastReadDate != nil }
            .sorted { $0.lastReadDate! > $1.lastReadDate! }
            .prefix(3)
            .map { $0 }
    }
    
    var filteredBooks: [Book] {
        if searchText.isEmpty {
            return bookManager.books
        } else {
            return bookManager.books.filter { $0.title.localizedCaseInsensitiveContains(searchText) || $0.author.localizedCaseInsensitiveContains(searchText) }
        }
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    
                    // Секция: Продолжить чтение
                    if !recentlyReadBooks.isEmpty {
                        VStack(alignment: .leading, spacing: 15) {
                            Text("Продолжить")
                                .font(.title3.weight(.bold))
                                .padding(.horizontal)
                            
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 15) {
                                    ForEach(recentlyReadBooks) { book in
                                        NavigationLink(destination: ReaderView(book: book, bookManager: bookManager)) {
                                            ContinueReadingCard(book: book, bookManager: bookManager)
                                        }
                                    }
                                }
                                .padding(.horizontal)
                            }
                        }
                    }
                    
                    // Секция: Библиотека
                    VStack(alignment: .leading, spacing: 15) {
                        Text("Библиотека")
                            .font(.title3.weight(.bold))
                            .padding(.horizontal)
                        
                        if filteredBooks.isEmpty {
                            emptyLibraryView
                        } else {
                            LazyVGrid(columns: columns, spacing: 25) {
                                ForEach(filteredBooks) { book in
                                    NavigationLink(destination: ReaderView(book: book, bookManager: bookManager)) {
                                        BookGridItem(book: book, bookManager: bookManager)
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
                            .padding(.horizontal)
                        }
                    }
                }
                .padding(.top)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Мои книги")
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
        .padding()
    }
    
    // MARK: - Handlers
    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            if let url = urls.first {
                Task {
                    _ = await bookManager.importBook(from: url)
                }
            }
        case .failure(let error):
            bookManager.errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Modern Grid Item
@MainActor
struct BookGridItem: View {
    let book: Book
    @ObservedObject var bookManager: BookManager
    @State private var coverImage: UIImage?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Обложка книги с градиентом
            ZStack {
                if let coverImage = coverImage {
                    Image(uiImage: coverImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(height: 220)
                        .clipped()
                } else {
                    // Градиентная обложка
                    let gradient = CoverGradient.generate(for: book)
                    LinearGradient(
                        colors: [gradient.start, gradient.end],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .frame(height: 220)
                    .overlay(
                        Image(systemName: "book.closed.fill")
                            .font(.system(size: 40))
                            .foregroundColor(.white.opacity(0.8))
                    )
                }
            }
            .cornerRadius(12)
            .shadow(color: .black.opacity(0.15), radius: 8, x: 0, y: 4)
            
            // Информация о книге
            VStack(alignment: .leading, spacing: 4) {
                Text(book.title)
                    .font(.headline)
                    .lineLimit(2)
                    .foregroundColor(.primary)
                
                Text(book.author)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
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
}

// MARK: - Continue Reading Card
struct ContinueReadingCard: View {
    let book: Book
    @ObservedObject var bookManager: BookManager
    @State private var coverImage: UIImage?
    
    var body: some View {
        HStack(spacing: 15) {
            // Мини-обложка
            ZStack {
                if let coverImage = coverImage {
                    Image(uiImage: coverImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 60, height: 80)
                        .clipped()
                } else {
                    let gradient = CoverGradient.generate(for: book)
                    LinearGradient(
                        colors: [gradient.start, gradient.end],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .frame(width: 60, height: 80)
                    .overlay(
                        Image(systemName: "text.book.closed")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.8))
                    )
                }
            }
            .cornerRadius(8)
            .shadow(color: .black.opacity(0.1), radius: 3, x: 0, y: 2)
            
            VStack(alignment: .leading, spacing: 5) {
                Text(book.title)
                    .font(.headline)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text(book.author)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                
                // Прогресс бар
                ProgressView(value: calculateProgress())
                    .tint(.blue)
                    .scaleEffect(x: 1, y: 0.6, anchor: .center)
            }
            
            Spacer()
            
            Image(systemName: "play.circle.fill")
                .font(.largeTitle)
                .foregroundColor(.blue)
        }
        .padding()
        .frame(width: 300)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.05), radius: 5, x: 0, y: 2)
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
        // Простая эмуляция прогресса
        return book.lastReadPosition > 0 ? 0.3 : 0.0
    }
}

// MARK: - Preview
#Preview {
    LibraryView()
}