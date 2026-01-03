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
    @State private var showReader = false
    @State private var selectedBook: Book?
    @State private var showingDeleteAlert = false
    @State private var bookToDelete: Book?
    
    var body: some View {
        NavigationStack {
            Group {
                if bookManager.isLoading {
                    ProgressView("Загрузка библиотеки...")
                } else if bookManager.books.isEmpty {
                    emptyLibraryView
                } else {
                    booksListView
                }
            }
            .navigationTitle("Библиотека")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        showFileImporter = true
                    }) {
                        Image(systemName: "plus")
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
                        .onDisappear {
                            selectedBook = nil
                        }
                }
            }
            .alert("Ошибка", isPresented: .constant(bookManager.errorMessage != nil), actions: {
                Button("OK") {
                    bookManager.errorMessage = nil
                }
            }, message: {
                if let error = bookManager.errorMessage {
                    Text(error)
                }
            })
        }
    }
    
    // MARK: - Empty State View
    private var emptyLibraryView: some View {
        VStack(spacing: 20) {
            Image(systemName: "book.closed.fill")
                .font(.system(size: 60))
                .foregroundStyle(.secondary)
            
            Text("Библиотека пуста")
                .font(.title2)
                .fontWeight(.medium)
            
            Text("Нажмите +, чтобы добавить FB2 файлы")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
            Button(action: {
                showFileImporter = true
            }) {
                Label("Добавить книгу", systemImage: "plus")
                    .font(.headline)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color.blue)
                    .foregroundStyle(.white)
                    .cornerRadius(10)
            }
            .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }
    
    // MARK: - Books List View
    private var booksListView: some View {
        List {
            ForEach(bookManager.books) { book in
                BookRow(book: book, bookManager: bookManager) {
                    selectedBook = book
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        showDeleteConfirmation(for: book)
                    } label: {
                        Label("Удалить", systemImage: "trash")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .alert("Удаление книги", isPresented: $showingDeleteAlert, actions: {
            Button("Отмена", role: .cancel) { }
            Button("Удалить", role: .destructive) {
                if let bookToDelete = bookToDelete {
                    bookManager.deleteBook(bookToDelete)
                }
            }
        }, message: {
            if let bookToDelete = bookToDelete {
                Text("Вы уверены, что хотите удалить \"\(bookToDelete.title)\"?")
            } else {
                Text("Вы уверены, что хотите удалить эту книгу?")
            }
        })
    }
    
    // MARK: - File Import Handler
    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            
            // Импортируем книгу
            if bookManager.importBook(from: url) {
                // Успех - книга добавлена
                print("Book imported successfully")
            }
            
        case .failure(let error):
            bookManager.errorMessage = error.localizedDescription
        }
    }
    
    // MARK: - Delete Confirmation
    private func showDeleteConfirmation(for book: Book) {
        bookToDelete = book
        showingDeleteAlert = true
    }
}

// MARK: - Book Row View
struct BookRow: View {
    let book: Book
    @ObservedObject var bookManager: BookManager
    let action: () -> Void
    
    @State private var coverImage: UIImage?
    @State private var isLoadingCover = false
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                // Обложка книги (асинхронная загрузка)
                ZStack {
                    if let coverImage = coverImage {
                        Image(uiImage: coverImage)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        if isLoadingCover {
                            ProgressView()
                                .frame(width: 20, height: 20)
                        } else {
                            Color.blue.opacity(0.1)
                            Image(systemName: "book.closed.fill")
                                .font(.title2)
                                .foregroundStyle(.blue)
                        }
                    }
                }
                .frame(width: 50, height: 70)
                .cornerRadius(6)
                .shadow(radius: 2)
                .onAppear {
                    loadCoverIfNeeded()
                }
                
                VStack(alignment: .leading, spacing: 6) {
                    Text(book.title)
                        .font(.headline)
                        .lineLimit(2)
                        .foregroundStyle(.primary)
                    
                    Text(book.author)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    
                    if let date = book.lastReadDate {
                        Text("Прочитано: \(date, formatter: dateFormatter)")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                
                Spacer()
                
                if book.lastReadPosition > 0 {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.caption)
                }
            }
            .padding(.vertical, 4)
        }
    }
    
    private var dateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }
    
    private func loadCoverIfNeeded() {
        // Не загружаем, если уже загружено или в процессе
        guard coverImage == nil, !isLoadingCover else { return }
        
        isLoadingCover = true
        
        // Асинхронная загрузка обложки с использованием .task
        Task {
            let image = bookManager.loadCover(for: book)
            await MainActor.run {
                self.coverImage = image
                self.isLoadingCover = false
            }
        }
    }
}

// MARK: - Preview
#Preview {
    LibraryView()
}