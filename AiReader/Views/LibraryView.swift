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
    @EnvironmentObject var bookManager: BookManager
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
                VStack(alignment: .leading, spacing: 25) {
                    
                    // Заголовок
                    Text("Библиотека")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .padding(.horizontal)
                        .padding(.top, 10)
                    
                    // HERO CARD: Последняя книга (самая важная)
                    if let lastBook = recentlyReadBooks.first {
                        NavigationLink(destination: ReaderView(book: lastBook)) {
                            HStack(spacing: 20) {
                                // Обложка
                                BookCoverView(book: lastBook, size: CGSize(width: 80, height: 120))
                                    .shadow(radius: 5, x: 0, y: 5)
                                
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("ПРОДОЛЖИТЬ ЧТЕНИЕ")
                                        .font(.caption)
                                        .fontWeight(.bold)
                                        .foregroundColor(.secondary)
                                    
                                    Text(lastBook.title)
                                        .font(.title3)
                                        .fontWeight(.bold)
                                        .foregroundColor(.primary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                    
                                    HStack {
                                        // Вычисляем процент для текста
                                        let percent = Int(calculateProgress(lastBook) * 100)
                                        
                                        Text("\(percent)% прочитано")
                                            .font(.subheadline)
                                            .foregroundColor(.secondary)
                                        
                                        Spacer()
                                        
                                        // Индикатор прогресса
                                        ProgressView(value: calculateProgress(lastBook))
                                            .frame(width: 60)
                                            .tint(.blue)
                                    }
                                }
                                Spacer()
                            }
                            .padding(20)
                            .background(Color(uiColor: .secondarySystemBackground))
                            .cornerRadius(20)
                            .padding(.horizontal)
                        }
                    }
                    
                    // СЕТКА КНИГ
                    if !filteredBooks.isEmpty {
                        LazyVGrid(columns: columns, spacing: 25) {
                            ForEach(filteredBooks) { book in
                                NavigationLink(destination: ReaderView(book: book)) {
                                    VStack(alignment: .leading, spacing: 10) {
                                        BookCoverView(book: book, size: CGSize(width: (UIScreen.main.bounds.width / 2) - 40, height: 240))
                                            .cornerRadius(12)
                                            .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
                                        
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(book.title)
                                                .font(.headline)
                                                .lineLimit(1)
                                                .foregroundColor(.primary)
                                            Text(book.author)
                                                .font(.subheadline)
                                                .foregroundColor(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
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
                    } else if recentlyReadBooks.isEmpty {
                        // Пустая библиотека
                        emptyLibraryView
                    }
                }
                .padding(.bottom)
            }
            .background(Color(uiColor: .systemGroupedBackground))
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
    
    // MARK: - Helpers
    private func calculateProgress(_ book: Book) -> Double {
        // Если общее количество известно и больше 0
        if book.totalParagraphs > 0 {
            return Double(book.lastReadPosition) / Double(book.totalParagraphs)
        }
        
        // Fallback для старых книг или если еще не открывали
        return 0.0
    }
}

// MARK: - Book Cover View (Replaces GridItem and ContinueReading)
@MainActor
struct BookCoverView: View {
    let book: Book
    let size: CGSize
    @EnvironmentObject var bookManager: BookManager
    @State private var coverImage: UIImage?
    
    var body: some View {
        ZStack {
            if let coverImage = coverImage {
                Image(uiImage: coverImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .clipped()
            } else {
                // Градиентная обложка на основе хеша названия
                let gradient = CoverGradient.generate(for: book)
                LinearGradient(
                    colors: [gradient.start, gradient.end],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .frame(width: size.width, height: size.height)
                .overlay(
                    VStack(spacing: 8) {
                        Image(systemName: "book.closed.fill")
                            .font(.system(size: size.width * 0.25))
                            .foregroundColor(.white.opacity(0.9))
                        Text(book.title.prefix(1))
                            .font(.system(size: size.width * 0.2, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.8))
                    }
                )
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

// MARK: - Preview
#Preview {
    LibraryView()
        .environmentObject(BookManager())
}