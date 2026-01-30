import SwiftUI
import UniformTypeIdentifiers
import SwiftData

// MARK: - Enums & Delegates

struct FolderDropDelegate: DropDelegate {
    let item: Folder
    var items: Binding<[Folder]>
    @Binding var draggingItemId: String?
    var onMove: (IndexSet, Int) -> Void
    
    func dropEntered(info: DropInfo) {
        // Only accept if dragging text/string
        guard info.hasItemsConforming(to: [.text]) else { return }
        
        // If we have a tracked drag item ID, use it for live reorder
        guard let draggingId = draggingItemId else { return }
        
        // Find indices
        guard let fromIndex = items.wrappedValue.firstIndex(where: { $0.id.uuidString == draggingId }),
              let toIndex = items.wrappedValue.firstIndex(of: item),
              fromIndex != toIndex else { return }
        
        withAnimation {
            onMove(IndexSet(integer: fromIndex), toIndex > fromIndex ? toIndex + 1 : toIndex)
        }
    }
    
    func dropUpdated(info: DropInfo) -> DropProposal? {
        return DropProposal(operation: .move)
    }
    
    func performDrop(info: DropInfo) -> Bool {
        draggingItemId = nil
        return true
    }
    
    func validateDrop(info: DropInfo) -> Bool {
        return info.hasItemsConforming(to: [.text])
    }
}

enum LibraryFilter: String, CaseIterable, Identifiable {
    case reading = "Читаю"
    case all = "Все"
    case finished = "Прочитанные"
    
    var id: String { rawValue }
}

enum LibrarySortOption: String, CaseIterable, Identifiable {
    case recent = "Недавно открытые"
    case title = "По названию"
    case author = "По автору"
    case dateAdded = "Недавно добавленные"
    
    var id: String { rawValue }
}

enum LibraryViewMode: String, CaseIterable, Identifiable {
    case list = "list"
    case grid = "grid"
    
    var id: String { rawValue }
}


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
    
    // New Folder & Edit State
    @State private var selectedFolder: Folder?
    @State private var showCreateFolder = false
    @State private var newFolderName = ""
    @State private var bookToEdit: Book?
    @State private var bookToMove: Book?
    @State private var showMoveToFolder = false
    @State private var folderToRename: Folder?
    @State private var startRenameFolder = false
    @State private var draggingItemId: String? // For folder reordering
    
    // P1 FIX: Cache gradient colors to avoid repeated image processing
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
    
    private func updateCachedBooks() {
        // Update recently read book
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
    
    private var sectionTitle: String {
        switch selectedFilter {
        case .all: return "Моя библиотека"
        case .reading: return "Сейчас читаю"
        case .finished: return "Прочитанные"
        }
    }
    
    var body: some View {
        NavigationStack {
            modifiers(content: mainLibraryLayout)
                .toolbar { libraryToolbar }
        }
    }
    
    @ViewBuilder
    private var mainLibraryLayout: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()
            
            mainContentView
            
            ImportLoadingOverlay(isPresented: isImporting, message: "Импорт книги...")
        }
        .searchable(text: $searchText, prompt: "Поиск книги или автора...")
    }
}

// MARK: - Subviews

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
                // P1 FIX: Debounce search to avoid excessive filtering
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
    
    @ToolbarContentBuilder
    private var libraryToolbar: some ToolbarContent {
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
    
    private var subscriptionSettingsSheet: some View {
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
}

// MARK: - Subviews

private extension LibraryView {
    
    var mainContentView: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                filterChips
                librarySection
            }
            .padding(.top, 8)
        }
        .scrollIndicators(.hidden)
    }
    
    @ViewBuilder
    var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(LibraryFilter.allCases) { filter in
                    Button {
                        Haptics.selection()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            selectedFilter = filter
                        }
                    } label: {
                        Text(filter.rawValue)
                            .font(.system(.subheadline, design: .rounded))
                            .fontWeight(selectedFilter == filter ? .bold : .medium)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .background(
                                Capsule()
                                    .fill(selectedFilter == filter ? Color.blue : Color.primary.opacity(0.06))
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(selectedFilter == filter ? .white.opacity(0.2) : .clear, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .liquidGlass(cornerRadius: 100, highlightOpacity: selectedFilter == filter ? 0.3 : 0.1)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        
        if !bookManager.folders.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { // Compact spacing
                    // New Folder Button
                    Button {
                        Haptics.selection()
                        showCreateFolder = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(.caption, design: .rounded)) // Compact font
                            .fontWeight(.bold)
                            .padding(10) // Compact padding
                            .background(
                                Circle()
                                    .fill(Color.secondary.opacity(0.1))
                            )
                    }
                    .buttonStyle(.plain)
                    
                    // "All Folders" option
                    Button {
                        Haptics.selection()
                        withAnimation { selectedFolder = nil }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "tray.full")
                                .font(.caption)
                            Text("Все") // Shortened name
                        }
                        .font(.system(.caption, design: .rounded)) // Compact font
                        .fontWeight(selectedFolder == nil ? .bold : .medium)
                        .padding(.horizontal, 12) // Compact padding
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(selectedFolder == nil ? Color.blue.opacity(0.15) : Color.primary.opacity(0.04))
                        )
                    }
                    .buttonStyle(.plain)
                    
                    ForEach(bookManager.folders) { folder in
                        Button {
                            Haptics.selection()
                            withAnimation {
                                if selectedFolder?.id == folder.id {
                                    selectedFolder = nil
                                } else {
                                    selectedFolder = folder
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "folder.fill")
                                    .font(.caption)
                                Text(folder.name)
                                Text("\(folder.bookCount)")
                                    .font(.system(size: 10, weight: .bold)) // Smaller count
                                    .padding(.horizontal, 5)
                                    .background(Color.primary.opacity(0.1))
                                    .clipShape(Capsule())
                            }
                            .font(.system(.caption, design: .rounded)) // Compact font
                            .fontWeight(selectedFolder?.id == folder.id ? .bold : .medium)
                            .padding(.horizontal, 12) // Compact padding
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(selectedFolder?.id == folder.id ? Color.blue.opacity(0.15) : Color.primary.opacity(0.04))
                            )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                newFolderName = folder.name
                                folderToRename = folder
                                startRenameFolder = true
                            } label: {
                                Label("Переименовать", systemImage: "pencil")
                            }
                            
                            Button(role: .destructive) {
                                Task { await bookManager.deleteFolder(folder) }
                            } label: {
                                Label("Удалить папку", systemImage: "trash")
                            }
                        }
                        .onDrag {
                            draggingItemId = folder.id.uuidString
                            return NSItemProvider(object: folder.id.uuidString as NSString)
                        }
                        .onDrop(of: [.text], delegate: FolderDropDelegate(item: folder, items: $bookManager.folders, draggingItemId: $draggingItemId, onMove: bookManager.moveFolder))
                    }
                }
                .padding(.horizontal)
            }
        } else {
             // Show "New Folder" button even if no folders exist yet
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { // Compact spacing
                    // New Folder Button
                    Button {
                        Haptics.selection()
                        showCreateFolder = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(.caption, design: .rounded)) // Compact font
                            .fontWeight(.bold)
                            .padding(10) // Compact padding
                            .background(
                                Circle()
                                    .fill(Color.secondary.opacity(0.1))
                            )
                    }
                    .buttonStyle(.plain)
                    
                    // "All Folders" option
                    Button {
                        Haptics.selection()
                        withAnimation { selectedFolder = nil }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "tray.full")
                                .font(.caption)
                            Text("Все") // Shortened name
                        }
                        .font(.system(.caption, design: .rounded)) // Compact font
                        .fontWeight(selectedFolder == nil ? .bold : .medium)
                        .padding(.horizontal, 12) // Compact padding
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(selectedFolder == nil ? Color.blue.opacity(0.15) : Color.primary.opacity(0.04))
                        )
                    }
                    .buttonStyle(.plain)
                    
                    ForEach(bookManager.folders) { folder in
                        Button {
                            Haptics.selection()
                            withAnimation {
                                if selectedFolder?.id == folder.id {
                                    selectedFolder = nil
                                } else {
                                    selectedFolder = folder
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "folder.fill")
                                    .font(.caption)
                                Text(folder.name)
                                Text("\(folder.bookCount)")
                                    .font(.system(size: 10, weight: .bold)) // Smaller count
                                    .padding(.horizontal, 5)
                                    .background(Color.primary.opacity(0.1))
                                    .clipShape(Capsule())
                            }
                            .font(.system(.caption, design: .rounded)) // Compact font
                            .fontWeight(selectedFolder?.id == folder.id ? .bold : .medium)
                            .padding(.horizontal, 12) // Compact padding
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(selectedFolder?.id == folder.id ? Color.blue.opacity(0.15) : Color.primary.opacity(0.04))
                            )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                newFolderName = folder.name
                                folderToRename = folder
                                startRenameFolder = true
                            } label: {
                                Label("Переименовать", systemImage: "pencil")
                            }
                            
                            Button(role: .destructive) {
                                Task { await bookManager.deleteFolder(folder) }
                            } label: {
                                Label("Удалить папку", systemImage: "trash")
                            }
                        }
                        .onDrag {
                            draggingItemId = folder.id.uuidString
                            return NSItemProvider(object: folder.id.uuidString as NSString)
                        }
                        .onDrop(of: [.text], delegate: FolderDropDelegate(item: folder, items: $bookManager.folders, draggingItemId: $draggingItemId, onMove: bookManager.moveFolder))
                    }
                }
                .padding(.horizontal)
            }
        }
    }
    
    
    var librarySection: some View {
        VStack(alignment: .leading, spacing: 16) {
            librarySectionHeader
            
            if filteredAndSortedBooks.isEmpty {
                emptyStateView
            } else {
                booksContent
            }
        }
    }
    
    var librarySectionHeader: some View {
        HStack(spacing: 16) {
            Text(sectionTitle)
                .font(.title2)
                .fontWeight(.bold)
            
            Spacer()
            
            HStack(spacing: 8) {
                // View Mode Toggle
                Button {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                        viewMode = viewMode == .list ? .grid : .list
                    }
                } label: {
                    Image(systemName: viewMode == .list ? "square.grid.2x2" : "list.bullet")
                        .font(.title3)
                        .foregroundColor(.blue)
                }
                .buttonStyle(.plain)
                
                Menu {
                    Picker("Сортировка", selection: $sortOption) {
                        ForEach(LibrarySortOption.allCases) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down.circle")
                        .font(.title2)
                        .foregroundColor(.blue)
                }
            }
        }
        .padding(.horizontal)
    }
    
    @ViewBuilder
    var booksContent: some View {
        let books = filteredAndSortedBooks
        
        if viewMode == .list {
            LazyVStack(spacing: 12) {
                ForEach(books) { book in
                    bookItem(book)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 100)
        } else {
            LazyVGrid(columns: [
                GridItem(.flexible(), spacing: 16),
                GridItem(.flexible(), spacing: 16)
            ], spacing: 20) {
                ForEach(books) { book in
                    bookGridItem(book)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 100)
        }
    }
    
    @ViewBuilder
    func bookItem(_ book: Book) -> some View {
        let isRecent = book.id == recentlyReadBook?.id
        NavigationLink(destination: ReaderView(book: book)) {
            BookListItem(book: book, showContinueBadge: isRecent)
        }
        .buttonStyle(ScaleButtonStyle())
        .contextMenu {
            bookContextMenu(book)
        }
    }
    
    @ViewBuilder
    func bookGridItem(_ book: Book) -> some View {
        let isRecent = book.id == recentlyReadBook?.id
        NavigationLink(destination: ReaderView(book: book)) {
            BookGridItem(book: book, showContinueBadge: isRecent)
        }
        .buttonStyle(ScaleButtonStyle())
        .contextMenu {
            bookContextMenu(book)
        }
    }
    
    @ViewBuilder
    func bookContextMenu(_ book: Book) -> some View {
        Button {
            Haptics.light()
            toggleFinished(book)
        } label: {
            Label(
                book.isFinished ? "Отметить непрочитанной" : "Отметить прочитанной",
                systemImage: book.isFinished ? "book.closed" : "checkmark.circle"
            )
        }
        
        Button {
            bookToMove = book
            showMoveToFolder = true
        } label: {
            Label("В папку...", systemImage: "folder.badge.plus")
        }
        
        Button {
            bookToEdit = book
        } label: {
            Label("Редактировать", systemImage: "pencil")
        }
        
        Button(role: .destructive) {
            Haptics.medium()
            bookToDelete = book
            showDeleteConfirmation = true
        } label: {
            Label("Удалить", systemImage: "trash")
        }
    }
    

    
// MARK: - Actions
    
    var emptyStateView: some View {
        VStack(spacing: 20) {
            Spacer()
            
            Image(systemName: "books.vertical")
                .font(.system(size: 60))
                .foregroundStyle(.secondary.opacity(0.5))
            
            emptyStateText
            
            if searchText.isEmpty && selectedFilter == .all {
                Button { showFileImporter = true } label: {
                    Text("Добавить книгу")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.top, 10)
            }
            
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
    
    @ViewBuilder
    var emptyStateText: some View {
        VStack(spacing: 8) {
            if !searchText.isEmpty {
                Text("Ничего не найдено")
                    .font(.headline)
                Text("Попробуйте изменить поисковый запрос")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                switch selectedFilter {
                case .reading:
                    Text("Вы пока ничего не читаете")
                        .font(.headline)
                case .finished:
                    Text("Нет прочитанных книг")
                        .font(.headline)
                    Text("Прочитайте книгу более чем на 95%, чтобы она появилась здесь")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                case .all:
                    if let folder = selectedFolder {
                        Text("В папке \"\(folder.name)\" нет книг")
                            .font(.headline)
                        Text("Переместите сюда книги из общей библиотеки")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    } else {
                        Text("Библиотека пуста")
                            .font(.headline)
                        Text("Добавьте вашу первую книгу (.fb2)")
                            .font(.subheadline)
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
    
    func toggleFinished(_ book: Book) {
        let newPosition: Int
        let message: String
        
        if book.isFinished {
            // Mark as unread - reset position to 0
            newPosition = 0
            message = "Отмечена как непрочитанная"
        } else {
            // Mark as finished - set position to end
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
                    
                    // Create Chronicle Event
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

// MARK: - BookCard (Unified)

struct BookCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let book: Book
    var showContinueBadge: Bool = false
    
    var body: some View {
        HStack(spacing: 0) {
            BookCoverView(book: book, size: CGSize(width: 96, height: 144))
            
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(book.title)
                            .font(.system(.headline, design: .rounded))
                            .fontWeight(.bold)
                            .foregroundColor(.primary)
                            .lineLimit(2)
                        
                        Text(book.author)
                            .font(.system(.subheadline, design: .rounded))
                            .fontWeight(.medium)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    
                    Spacer(minLength: 4)
                    
                    Spacer(minLength: 4)
                    
                    if book.progress > 0 || showContinueBadge {
                        progressSection
                    }
                }
                .padding(.vertical, 12)
                
                if !showContinueBadge {
                    Spacer()
                    
                    if book.isFinished {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.subheadline)
                            .foregroundStyle(.blue)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.primary.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    Color.primary.opacity(0.06),
                    lineWidth: 1
                )
        )
        .shadow(
            color: .clear,
            radius: 12, x: 0, y: 6
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
    
    private var progressSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(Int(book.progress * 100))%")
                    .font(.system(.caption2, design: .rounded))
                    .fontWeight(.bold)
                    .foregroundColor(.primary)
                
                Spacer()
                
                if showContinueBadge {
                    HStack(spacing: 4) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 8, weight: .bold))
                        Text("Продолжить")
                            .font(.system(size: 9, weight: .black))
                    }
                    .foregroundColor(.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.1))
                    .clipShape(Capsule())
                }
            }
            
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.1))
                    
                    Capsule()
                        .fill(Color.primary)
                        .frame(width: geo.size.width * book.progress)
                }
            }
            .frame(height: 3)
        }
    }
}


struct BookListItem: View {
    let book: Book
    var showContinueBadge: Bool = false
    
    var body: some View {
        BookCard(book: book, showContinueBadge: showContinueBadge)
    }
}

struct BookGridItem: View {
    let book: Book
    var showContinueBadge: Bool = false
    
    var body: some View {
        BookGridCard(book: book, showContinueBadge: showContinueBadge)
    }
}

struct BookGridCard: View {
    let book: Book
    var showContinueBadge: Bool = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            BookCoverView(book: book, size: CGSize(width: (UIScreen.main.bounds.width - 48) / 2, height: ((UIScreen.main.bounds.width - 48) / 2) * 1.5))
                .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(book.title)
                    .font(.system(.subheadline, design: .rounded))
                    .fontWeight(.bold)
                    .foregroundColor(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                
                Text(book.author)
                    .font(.system(.caption, design: .rounded))
                    .fontWeight(.medium)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 4)
            
            if book.progress > 0 || showContinueBadge {
                gridProgressSection
                    .padding(.horizontal, 4)
            }
        }
        .padding(.bottom, 8)
    }
    
    private var gridProgressSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.1))
                    
                    Capsule()
                        .fill(Color.primary)
                        .frame(width: geo.size.width * book.progress)
                }
            }
            .frame(height: 2)
            
            if showContinueBadge {
                Text("\(Int(book.progress * 100))%")
                    .font(.system(size: 8, weight: .bold, design: .rounded))
                    .foregroundColor(.secondary)
            }
        }
    }
}

// MARK: - BookCoverView

struct BookCoverView: View {
    let book: Book
    let size: CGSize
    @EnvironmentObject private var bookManager: BookManager
    @State private var coverImage: UIImage?
    
    var body: some View {
        ZStack {
            if let image = coverImage {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .clipped()
            } else {
                FallbackCoverView(book: book, size: size)
            }
            
            coverOverlay
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .task(id: book) {
            coverImage = bookManager.loadCover(for: book)
        }
    }
    
    private var coverOverlay: some View {
        ZStack {
            // Glare effect (Top highlight only)
            LinearGradient(
                colors: [.white.opacity(0.15), .clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .blendMode(.overlay)
        }
    }
}

// MARK: - FallbackCoverView

private struct FallbackCoverView: View {
    let book: Book
    let size: CGSize
    
    private var palette: (primary: Color, secondary: Color, accent: Color) {
        CoverGradient.getPalette(for: book)
    }
    
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [palette.primary, palette.secondary],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            
            decorativeCircles
            titleContent
        }
    }
    
    private var decorativeCircles: some View {
        ZStack {
            Circle()
                .fill(palette.accent.opacity(0.15))
                .frame(width: size.width * 0.8)
                .offset(x: size.width * 0.3, y: -size.height * 0.2)
                .blur(radius: 20)
            
            Circle()
                .fill(palette.primary.opacity(0.2))
                .frame(width: size.width * 0.6)
                .offset(x: -size.width * 0.2, y: size.height * 0.3)
                .blur(radius: 15)
        }
    }
    
    private var titleContent: some View {
        VStack(spacing: 8) {
            Spacer()
            
            decorativeLine
            
            Text(book.title.prefix(1).uppercased())
                .font(.system(size: size.width * 0.35, weight: .bold, design: .serif))
                .foregroundStyle(
                    .linearGradient(
                        colors: [.white.opacity(0.9), .white.opacity(0.6)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            
            decorativeLine
            
            Spacer()
            
            Text(book.author.prefix(1).uppercased())
                .font(.system(size: size.width * 0.12, weight: .medium, design: .serif))
                .foregroundColor(.white.opacity(0.5))
                .padding(.bottom, 12)
        }
    }
    
    private var decorativeLine: some View {
        RoundedRectangle(cornerRadius: 1)
            .fill(.white.opacity(0.3))
            .frame(width: size.width * 0.4, height: 2)
    }
}

// MARK: - ScaleButtonStyle

struct ScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// MARK: - Preview

#Preview {
    LibraryView()
        .environmentObject(BookManager(modelContainer: AiReaderApp.sharedModelContainer))
        .modelContainer(AiReaderApp.sharedModelContainer)
}
