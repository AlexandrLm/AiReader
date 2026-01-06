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
    
    // Адаптивная сетка
    let columns = [
        GridItem(.adaptive(minimum: 150, maximum: 180), spacing: 24, alignment: .top)
    ]
    
    // Книги для продолжения чтения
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
            ZStack {
                // Background
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 32) {
                        
                        // Custom Header
                        headerView
                        
                        // Hero Card Section
                        if let lastBook = recentlyReadBooks.first {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Продолжить чтение")
                                    .font(.title3)
                                    .fontWeight(.bold)
                                    .padding(.horizontal)
                                    .opacity(0.8)
                                
                                NavigationLink(destination: ReaderView(book: lastBook)) {
                                    HeroBookCard(book: lastBook)
                                }
                                .buttonStyle(ScaleButtonStyle())
                            }
                        }
                        
                        // Library Grid Section
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Моя библиотека")
                                .font(.title2)
                                .fontWeight(.bold)
                                .padding(.horizontal)
                            
                            if !filteredBooks.isEmpty {
                                LazyVGrid(columns: columns, spacing: 30) {
                                    ForEach(Array(filteredBooks.enumerated()), id: \.element.id) { index, book in
                                        NavigationLink(destination: ReaderView(book: book)) {
                                            BookGridItem(book: book)
                                        }
                                        .buttonStyle(ScaleButtonStyle())
                                        .transition(.asymmetric(
                                            insertion: .move(edge: .bottom).combined(with: .opacity),
                                            removal: .opacity
                                        ))
                                        .contextMenu {
                                            Button(role: .destructive) {
                                                withAnimation {
                                                    bookManager.deleteBook(book)
                                                }
                                            } label: {
                                                Label("Удалить", systemImage: "trash")
                                            }
                                        }
                                    }
                                }
                                .padding(.horizontal, 20)
                                .padding(.bottom, 100)
                            } else if recentlyReadBooks.isEmpty {
                                emptyLibraryView
                            }
                        }
                    }
                    .padding(.top, 10)
                }
                
                // Floating Action Button
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button(action: { showFileImporter = true }) {
                            Image(systemName: "plus")
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 60, height: 60)
                                .background(
                                    Circle()
                                        .fill(Color.blue.gradient)
                                        .shadow(color: .blue.opacity(0.4), radius: 10, x: 0, y: 10)
                                )
                        }
                        .padding(.trailing, 24)
                        .padding(.bottom, 24)
                    }
                }
            }
            .navigationBarHidden(true) // We use custom header
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [UTType.item], // In real app use UTType for fb2 if available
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
    
    // MARK: - Subviews
    
    private var headerView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(getDateString())
                    .font(.caption)
                    .fontWeight(.semibold)
                    .textCase(.uppercase)
                    .foregroundStyle(.secondary)
                Text("AiReader")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
            }
            Spacer()
            
            // Avatar / Profile placeholder
            Circle()
                .fill(Color.gray.opacity(0.2))
                .frame(width: 40, height: 40)
                .overlay(Image(systemName: "person.fill").foregroundStyle(.gray))
        }
        .padding(.horizontal)
        .padding(.top, 10)
    }
    
    private var emptyLibraryView: some View {
        VStack(spacing: 24) {
            ZStack {
                Circle()
                    .fill(Color.blue.opacity(0.1))
                    .frame(width: 120, height: 120)
                Image(systemName: "books.vertical.fill")
                    .font(.system(size: 50))
                    .foregroundStyle(.blue)
            }
            .padding(.top, 40)
            
            VStack(spacing: 8) {
                Text("Полка пуста")
                    .font(.title3)
                    .fontWeight(.bold)
                
                Text("Добавьте вашу первую книгу в формате .fb2")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            
            Button(action: { showFileImporter = true }) {
                Text("Добавить книгу")
                    .fontWeight(.semibold)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 14)
                    .background(Color.blue)
                    .foregroundColor(.white)
                    .cornerRadius(24)
                    .shadow(color: .blue.opacity(0.3), radius: 8, y: 4)
            }
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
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
    
    private func getDateString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, d MMM"
        formatter.locale = Locale(identifier: "ru_RU")
        return formatter.string(from: Date())
    }
}

// MARK: - Premium UI Components

struct HeroBookCard: View {
    let book: Book
    @EnvironmentObject var bookManager: BookManager
    
    var body: some View {
        ZStack {
            // Animated Mesh Gradient Background
            GeometryReader { geo in
                ZStack {
                    LinearGradient(
                        colors: [Color.blue.opacity(0.6), Color.purple.opacity(0.6)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    
                    Circle()
                        .fill(Color.cyan.opacity(0.4))
                        .frame(width: 200, height: 200)
                        .blur(radius: 60)
                        .offset(x: -50, y: -50)
                    
                    Circle()
                        .fill(Color.indigo.opacity(0.4))
                        .frame(width: 180, height: 180)
                        .blur(radius: 60)
                        .offset(x: 100, y: 80)
                }
                .mask(RoundedRectangle(cornerRadius: 28, style: .continuous))
            }
            
            // Content
            HStack(spacing: 24) {
                BookCoverView(book: book, size: CGSize(width: 90, height: 135))
                    .shadow(color: .black.opacity(0.25), radius: 12, x: 0, y: 8)
                
                VStack(alignment: .leading, spacing: 6) {
                    
                    Text(book.title)
                        .font(.title3)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .shadow(radius: 2)
                    
                    Text(book.author)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundColor(.white.opacity(0.9))
                        .lineLimit(1)
                    
                    Spacer()
                    
                    // Progress
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("\(calculatePercent(book))%")
                                .font(.caption.bold())
                                .foregroundColor(.white)
                            Spacer()
                        }
                        
                        // Fixed: ZStack instead of unsafe GeometryReader for width
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.white.opacity(0.3))
                                .frame(height: 5)
                            
                            GeometryReader { progressGeo in
                                Capsule()
                                    .fill(Color.white)
                                    .frame(width: progressGeo.size.width * CGFloat(calculateProgress(book)), height: 5)
                            }
                        }
                        .frame(height: 5)
                    }
                }
                .padding(.vertical, 8)
            }
            .padding(24)
        }
        .frame(height: 180)
        .padding(.horizontal)
        .shadow(color: .blue.opacity(0.2), radius: 15, x: 0, y: 10)
    }
    
    private func calculateProgress(_ book: Book) -> Double {
        guard book.totalParagraphs > 0 else { return 0 }
        return Double(book.lastReadPosition) / Double(book.totalParagraphs)
    }
    
    private func calculatePercent(_ book: Book) -> Int {
        return Int(calculateProgress(book) * 100)
    }
}

struct BookGridItem: View {
    let book: Book
    @EnvironmentObject var bookManager: BookManager
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            BookCoverView(book: book, size: CGSize(width: 160, height: 240))
                .aspectRatio(2/3, contentMode: .fill)
                .cornerRadius(16)
                .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(book.title)
                    .font(.system(.subheadline, design: .rounded))
                    .fontWeight(.bold)
                    .foregroundColor(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(height: 40, alignment: .topLeading)
                
                Text(book.author)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 4)
        }
    }
}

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
                // Fallback Gradient using BookModel struct
                let gradient = CoverGradient.generate(for: book)
                LinearGradient(
                    colors: [gradient.start, gradient.end],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .overlay(
                    VStack {
                        Spacer()
                        Text(book.title.prefix(1))
                            .font(.system(size: size.width * 0.4, weight: .bold, design: .serif))
                            .foregroundColor(.white.opacity(0.4))
                            .padding(.bottom, 20)
                    }
                )
            }
            
            // Premium Texture / Glare
            LinearGradient(
                colors: [.white.opacity(0.2), .clear, .black.opacity(0.1)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .blendMode(.overlay)
            
            // Spine effect
            LinearGradient(
                colors: [.black.opacity(0.4), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(0.5)
        }
        .frame(width: size.width, height: size.height)
        .cornerRadius(8) // Inner corner radius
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

struct ScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

#Preview {
    LibraryView()
        .environmentObject(BookManager())
}