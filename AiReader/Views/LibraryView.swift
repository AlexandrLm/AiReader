import SwiftUI
import UniformTypeIdentifiers
import SwiftData

// MARK: - LibraryView

@MainActor
struct LibraryView: View {
    @EnvironmentObject private var bookManager: BookManager
    @EnvironmentObject private var subscriptionManager: RevenueCatSubscriptionManager
    @Environment(\.modelContext) private var modelContext
    
    @State private var showFileImporter = false
    @State private var searchText = ""
    @State private var selectedFilter: LibraryFilter = .reading
    @State private var sortOption: LibrarySortOption = .recent
    @State private var showAbout = false
    @State private var showSubscriptionSettings = false
    @State private var toast: ToastItem?
    @State private var isImporting = false
    @State private var bookToDelete: Book?
    @State private var showDeleteConfirmation = false
    @State private var cachedBooks: [Book] = []
    @State private var cachedRecentBook: Book?
    @State private var searchDebounceTask: Task<Void, Never>?
    @AppStorage("libraryViewMode") private var viewMode: LibraryViewMode = .list
    
    // Folder & Edit State
    @State private var selectedFolder: Folder?
    @State private var showCreateFolder = false
    @State private var newFolderName = ""
    @State private var bookToEdit: Book?
    @State private var bookToMove: Book?
    @State private var showMoveToFolder = false
    @State private var folderToRename: Folder?
    @State private var startRenameFolder = false
    @State private var draggingItemId: String?
    
    @State private var gradientColorCache: [UUID: (start: Color, end: Color)] = [:]
    
    @Namespace private var animation
    
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, d MMM"
        formatter.locale = Locale(identifier: "ru_RU")
        return formatter
    }()
    
    private var filteredAndSortedBooks: [Book] {
        cachedBooks
    }
    
    private var recentlyReadBook: Book? {
        cachedRecentBook
    }
    
    private var sectionTitle: String {
        switch selectedFilter {
        case .all: return "Моя библиотека"
        case .reading: return "Сейчас читаю"
        case .finished: return "Прочитанные"
        }
    }
    
    // MARK: - Body
    
    var body: some View {
        NavigationStack {
            modifiers(content: mainLibraryLayout)
                .toolbar { libraryToolbar }
        }
    }
}

// MARK: - Main Layout

private extension LibraryView {
    
    @ViewBuilder
    var mainLibraryLayout: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()
            
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    LibraryFilterChipsView(
                        selectedFilter: $selectedFilter,
                        selectedFolder: $selectedFolder,
                        draggingItemId: $draggingItemId,
                        folders: bookManager.folders,
                        onCreateFolder: { showCreateFolder = true },
                        onRenameFolder: { folder in
                            newFolderName = folder.name
                            folderToRename = folder
                            startRenameFolder = true
                        },
                        onDeleteFolder: { folder in
                            Task { await bookManager.deleteFolder(folder) }
                        },
                        onMoveFolder: bookManager.moveFolder,
                        foldersBinding: $bookManager.folders
                    )
                    
                    LibraryContentView(
                        books: filteredAndSortedBooks,
                        recentlyReadBook: recentlyReadBook,
                        viewMode: viewMode,
                        sectionTitle: sectionTitle,
                        sortOption: $sortOption,
                        onToggleViewMode: {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                viewMode = viewMode == .list ? .grid : .list
                            }
                        },
                        onToggleFinished: toggleFinished,
                        onMoveToFolder: { book in
                            bookToMove = book
                            showMoveToFolder = true
                        },
                        onEdit: { book in bookToEdit = book },
                        onDelete: { book in
                            bookToDelete = book
                            showDeleteConfirmation = true
                        },
                        onAddBook: { showFileImporter = true },
                        searchText: searchText,
                        selectedFilter: selectedFilter,
                        selectedFolder: selectedFolder
                    )
                }
                .padding(.top, 8)
            }
            .scrollIndicators(.hidden)
            
            ImportLoadingOverlay(isPresented: isImporting, message: "Импорт книги...")
        }
        .searchable(text: $searchText, prompt: "Поиск книги или автора...")
    }
}

// MARK: - Modifiers

private extension LibraryView {
    
    @ViewBuilder
    func modifiers<Content: View>(content: Content) -> some View {
        content
            .sheet(item: $bookToEdit) { book in
                BookEditView(book: book)
            }
            .sheet(isPresented: $showMoveToFolder) {
                if let book = bookToMove {
                    FolderSelectionView(book: book)
                }
            }
            .alert("Новая папка", isPresented: $showCreateFolder) {
                TextField("Название", text: $newFolderName)
                Button("Отмена", role: .cancel) { newFolderName = "" }
                Button("Создать") {
                    let name = newFolderName
                    newFolderName = ""
                    Task { await bookManager.createFolder(name: name) }
                }
                .disabled(newFolderName.isEmpty)
            }
            .alert("Переименовать папку", isPresented: $startRenameFolder) {
                TextField("Название", text: $newFolderName)
                Button("Отмена", role: .cancel) {
                    newFolderName = ""
                    folderToRename = nil
                }
                Button("Сохранить") {
                    if let folder = folderToRename {
                        let name = newFolderName
                        Task { await bookManager.renameFolder(folder, newName: name) }
                    }
                    newFolderName = ""
                    folderToRename = nil
                }
                .disabled(newFolderName.isEmpty)
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [UTType.item],
                allowsMultipleSelection: false,
                onCompletion: handleFileImport
            )
            .alert("Ошибка", isPresented: .constant(bookManager.errorMessage != nil)) {
                Button("OK") { bookManager.errorMessage = nil }
            } message: {
                Text(bookManager.errorMessage ?? "")
            }
            .confirmationDialog(
                "Удалить книгу?",
                isPresented: $showDeleteConfirmation,
                titleVisibility: .visible
            ) {
                deleteDialogButtons
            } message: {
                if let book = bookToDelete {
                    Text("\"\(book.title)\" будет удалена из библиотеки.")
                }
            }
            .sheet(isPresented: $showAbout) { AboutView() }
            .sheet(isPresented: $showSubscriptionSettings) {
                subscriptionSettingsSheet
            }
            .toast($toast)
            .task {
                updateCachedBooks()
                await bookManager.preloadCovers(for: filteredAndSortedBooks)
            }
            .onChange(of: bookManager.books) { _, _ in
                updateCachedBooks()
            }
            .onChange(of: selectedFilter) { _, _ in
                updateCachedBooks()
                Task { await bookManager.preloadCovers(for: filteredAndSortedBooks) }
            }
            .onChange(of: sortOption) { _, _ in
                updateCachedBooks()
            }
            .onChange(of: searchText) { _, _ in
                searchDebounceTask?.cancel()
                searchDebounceTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    guard !Task.isCancelled else { return }
                    updateCachedBooks()
                }
            }
            .onChange(of: selectedFolder) { _, _ in
                updateCachedBooks()
            }
    }
}

// MARK: - Toolbar & Sheets

private extension LibraryView {
    
    @ToolbarContentBuilder
    var libraryToolbar: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            HStack(spacing: 16) {
                Button {
                    Haptics.light()
                    showAbout.toggle()
                } label: {
                    Image(systemName: "info.circle")
                        .font(.title3)
                }

                NavigationLink(destination: ReadingDiaryView()) {
                    Image(systemName: "book.pages")
                        .font(.title3)
                }
            }
            .foregroundStyle(.primary)
        }
        
        ToolbarItemGroup(placement: .navigationBarTrailing) {
            Button { showSubscriptionSettings.toggle() } label: {
                Label("Подписка", systemImage: subscriptionManager.isPro ? "crown.fill" : "crown")
                    .foregroundStyle(subscriptionManager.isPro ? .yellow : .primary)
            }
            
            Button { showFileImporter = true } label: {
                Label("Добавить", systemImage: "plus")
            }
        }
    }
    
    var subscriptionSettingsSheet: some View {
        NavigationStack {
            SubscriptionSettingsView()
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showSubscriptionSettings = false
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
        }
    }
    
    @ViewBuilder
    var deleteDialogButtons: some View {
        Button("Удалить", role: .destructive) {
            guard let book = bookToDelete else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                bookManager.deleteBook(book)
            }
            toast = ToastItem(message: "\"\(book.title)\" удалена", type: .success)
            bookToDelete = nil
        }
        Button("Отмена", role: .cancel) { bookToDelete = nil }
    }
}

// MARK: - Actions

private extension LibraryView {
    
    func updateCachedBooks() {
        cachedRecentBook = bookManager.books
            .filter { $0.lastReadDate != nil && !$0.isFinished }
            .max { ($0.lastReadDate ?? .distantPast) < ($1.lastReadDate ?? .distantPast) }
        
        var books = bookManager.books
        
        switch selectedFilter {
        case .all: break
        case .reading: books = books.filter { $0.lastReadDate != nil && !$0.isFinished }
        case .finished: books = books.filter { $0.isFinished }
        }
        
        if let folder = selectedFolder {
            books = books.filter { $0.folderId == folder.id }
        }
        
        if !searchText.isEmpty {
            let query = searchText.lowercased()
            books = books.filter {
                $0.title.localizedCaseInsensitiveContains(query) ||
                $0.author.localizedCaseInsensitiveContains(query)
            }
        }
        
        switch sortOption {
        case .recent:
            books.sort { ($0.lastReadDate ?? .distantPast) > ($1.lastReadDate ?? .distantPast) }
        case .title:
            books.sort { $0.title.localizedCompare($1.title) == .orderedAscending }
        case .author:
            books.sort { $0.author.localizedCompare($1.author) == .orderedAscending }
        case .dateAdded:
            books.reverse()
        }
        
        cachedBooks = books
    }
    
    func toggleFinished(_ book: Book) {
        let newPosition: Int
        let message: String
        
        if book.isFinished {
            newPosition = 0
            message = "Отмечена как непрочитанная"
        } else {
            newPosition = book.totalParagraphs
            message = "Отмечена как прочитанная"
        }
        
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            bookManager.saveProgress(for: book.id, position: newPosition, total: book.totalParagraphs)
            updateCachedBooks()
        }
        toast = ToastItem(message: message, type: .success)
    }
    
    func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            Task {
                withAnimation(.easeInOut(duration: 0.2)) { isImporting = true }
                let success = await bookManager.importBook(from: url)
                withAnimation(.easeInOut(duration: 0.2)) { isImporting = false }
                
                let generator = UINotificationFeedbackGenerator()
                if success {
                    generator.notificationOccurred(.success)
                    toast = ToastItem(message: "Книга успешно добавлена!", type: .success)
                    
                    if let newBook = bookManager.books.last {
                        let event = SDReadingEvent(
                            bookId: newBook.id,
                            bookTitle: newBook.title,
                            author: newBook.author,
                            type: "added"
                        )
                        modelContext.insert(event)
                    }
                } else {
                    generator.notificationOccurred(.error)
                    toast = ToastItem(message: "Не удалось импортировать книгу", type: .error)
                }
            }
        case .failure(let error):
            toast = ToastItem(message: error.localizedDescription, type: .error)
        }
    }
}

// MARK: - Preview

#Preview {
    LibraryView()
        .environmentObject(BookManager(modelContainer: AiReaderApp.sharedModelContainer))
        .modelContainer(AiReaderApp.sharedModelContainer)
}
