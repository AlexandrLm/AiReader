import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import Combine
import os

@MainActor
final class LibraryViewModel: ObservableObject {
    // MARK: - State: Filtering & Search
    @Published var searchText = "" {
        didSet { scheduleSearchDebounce() }
    }
    @Published var selectedFilter: LibraryFilter = .reading {
        didSet { updateCachedBooks() }
    }
    @Published var sortOption: LibrarySortOption = .recent {
        didSet { updateCachedBooks() }
    }
    @Published var selectedFolder: Folder? {
        didSet { updateCachedBooks() }
    }
    
    // MARK: - State: Data
    @Published private(set) var cachedBooks: [Book] = []
    @Published private(set) var cachedRecentBook: Book?
    
    // MARK: - State: UI Presentation
    @Published var isImporting = false
    @Published var toast: ToastItem?
    
    @Published var showFileImporter = false
    @Published var showAbout = false
    @Published var showSubscriptionSettings = false
    @Published var showDeleteConfirmation = false
    @Published var bookToDelete: Book?
    
    // MARK: - State: Folder & Edit
    @Published var showCreateFolder = false
    @Published var newFolderName = ""
    @Published var bookToEdit: Book?
    @Published var bookToMove: Book?
    @Published var showMoveToFolder = false
    @Published var folderToRename: Folder?
    @Published var startRenameFolder = false
    @Published var draggingItemId: String?
    
    private var searchDebounceTask: Task<Void, Never>?
    
    // References to inject
    private var bookManager: BookManager?
    private var modelContext: ModelContext?
    
    // MARK: - Setup
    func setup(bookManager: BookManager, modelContext: ModelContext) {
        self.bookManager = bookManager
        self.modelContext = modelContext
        updateCachedBooks()
    }
    
    // MARK: - Actions
    func onBooksChanged() {
        updateCachedBooks()
    }
    
    var sectionTitle: String {
        switch selectedFilter {
        case .all: return "Моя библиотека"
        case .reading: return "Сейчас читаю"
        case .finished: return "Прочитанные"
        }
    }
    
    private func scheduleSearchDebounce() {
        searchDebounceTask?.cancel()
        searchDebounceTask = Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: 300_000_000)
            } catch {
                Log.general.debug("Search debounce sleep interrupted: \(error.localizedDescription)")
            }
            guard !Task.isCancelled else { return }
            updateCachedBooks()
        }
    }
    
    func updateCachedBooks() {
        guard let bookManager = bookManager else { return }
        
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
        guard let bookManager = bookManager else { return }
        
        let newPosition: Int
        let message: String
        
        if book.isFinished {
            newPosition = 0
            message = String(localized: "Отмечена как непрочитанная")
        } else {
            newPosition = book.totalParagraphs
            message = String(localized: "Отмечена как прочитанная")
        }
        
        bookManager.saveProgress(for: book.id, position: newPosition, total: book.totalParagraphs)
        updateCachedBooks()
        
        toast = ToastItem(message: message, type: .success)
    }
    
    func confirmDelete(book: Book) {
        bookToDelete = book
        showDeleteConfirmation = true
    }
    
    func deleteBook() {
        guard let book = bookToDelete, let bookManager = bookManager else { return }
        bookManager.deleteBook(book)
        toast = ToastItem(message: "\"\(book.title)\" удалена", type: .success)
        bookToDelete = nil
    }
    
    func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first, let bookManager = bookManager, let modelContext = modelContext else { return }
            Task {
                isImporting = true
                let importedBook = await bookManager.importBook(from: url)
                isImporting = false
                
                let generator = UINotificationFeedbackGenerator()
                if let newBook = importedBook {
                    generator.notificationOccurred(.success)
                    toast = ToastItem(message: "Книга успешно добавлена!", type: .success)
                    
                    let event = SDReadingEvent(
                        bookId: newBook.id,
                        bookTitle: newBook.title,
                        author: newBook.author,
                        type: "added"
                    )
                    modelContext.insert(event)
                } else {
                    generator.notificationOccurred(.error)
                    toast = ToastItem(message: "Не удалось импортировать книгу", type: .error)
                }
            }
        case .failure(let error):
            toast = ToastItem(message: error.localizedDescription, type: .error)
        }
    }
    
    func createFolder() {
        guard let bookManager = bookManager, !newFolderName.isEmpty else { return }
        let name = newFolderName
        newFolderName = ""
        Task { await bookManager.createFolder(name: name) }
    }
    
    func renameFolder() {
        guard let bookManager = bookManager, let folder = folderToRename, !newFolderName.isEmpty else { return }
        let name = newFolderName
        newFolderName = ""
        folderToRename = nil
        Task { await bookManager.renameFolder(folder, newName: name) }
    }
    
    func deleteFolder(_ folder: Folder) {
        guard let bookManager = bookManager else { return }
        Task { await bookManager.deleteFolder(folder) }
    }
    
    func moveFolder(from source: IndexSet, to destination: Int) {
        guard let bookManager = bookManager else { return }
        bookManager.moveFolder(from: source, to: destination)
    }
}
