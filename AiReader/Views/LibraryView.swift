import SwiftUI
import UniformTypeIdentifiers
import SwiftData

// MARK: - LibraryView

@MainActor
struct LibraryView: View {
    @Environment(BookManager.self) private var bookManager
    @Environment(RevenueCatSubscriptionManager.self) private var subscriptionManager
    @Environment(\.modelContext) private var modelContext
    
    @State private var viewModel = LibraryViewModel()
    
    @AppStorage("libraryViewMode") private var viewMode: LibraryViewMode = .list
    
    @State private var gradientColorCache: [UUID: (start: Color, end: Color)] = [:]
    @Namespace private var animation
    
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, d MMM"
        formatter.locale = Locale(identifier: "ru_RU")
        return formatter
    }()
    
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
        @Bindable var bookManager = bookManager
        ZStack {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()
            
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    LibraryFilterChipsView(
                        selectedFilter: $viewModel.selectedFilter,
                        selectedFolder: $viewModel.selectedFolder,
                        draggingItemId: $viewModel.draggingItemId,
                        folders: bookManager.folders,
                        onCreateFolder: { viewModel.showCreateFolder = true },
                        onRenameFolder: { folder in
                            viewModel.newFolderName = folder.name
                            viewModel.folderToRename = folder
                            viewModel.startRenameFolder = true
                        },
                        onDeleteFolder: { folder in
                            viewModel.deleteFolder(folder)
                        },
                        onMoveFolder: viewModel.moveFolder,
                        foldersBinding: $bookManager.folders
                    )
                    
                    LibraryContentView(
                        books: viewModel.cachedBooks,
                        recentlyReadBook: viewModel.cachedRecentBook,
                        viewMode: viewMode,
                        sectionTitle: viewModel.sectionTitle,
                        sortOption: $viewModel.sortOption,
                        onToggleViewMode: {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                viewMode = viewMode == .list ? .grid : .list
                            }
                        },
                        onToggleFinished: viewModel.toggleFinished,
                        onMoveToFolder: { book in
                            viewModel.bookToMove = book
                            viewModel.showMoveToFolder = true
                        },
                        onEdit: { book in viewModel.bookToEdit = book },
                        onDelete: { book in
                            viewModel.confirmDelete(book: book)
                        },
                        onAddBook: { viewModel.showFileImporter = true },
                        searchText: viewModel.searchText,
                        selectedFilter: viewModel.selectedFilter,
                        selectedFolder: viewModel.selectedFolder
                    )
                }
                .padding(.top, 8)
            }
            .scrollIndicators(.hidden)
            
            ImportLoadingOverlay(isPresented: viewModel.isImporting, message: "Импорт книги...")
            ImportLoadingOverlay(isPresented: bookManager.isImportingExternal, message: "Импорт книги...")
        }
        .searchable(text: $viewModel.searchText, prompt: "Поиск книги или автора...")
    }
}

// MARK: - Modifiers

private extension LibraryView {
    
    @ViewBuilder
    func modifiers<Content: View>(content: Content) -> some View {
        content
            .sheet(item: $viewModel.bookToEdit) { book in
                BookEditView(book: book)
            }
            .sheet(isPresented: $viewModel.showMoveToFolder) {
                if let book = viewModel.bookToMove {
                    FolderSelectionView(book: book)
                }
            }
            .alert("Новая папка", isPresented: $viewModel.showCreateFolder) {
                TextField("Название", text: $viewModel.newFolderName)
                Button("Отмена", role: .cancel) { viewModel.newFolderName = "" }
                Button("Создать") {
                    viewModel.createFolder()
                }
                .disabled(viewModel.newFolderName.isEmpty)
            }
            .alert("Переименовать папку", isPresented: $viewModel.startRenameFolder) {
                TextField("Название", text: $viewModel.newFolderName)
                Button("Отмена", role: .cancel) {
                    viewModel.newFolderName = ""
                    viewModel.folderToRename = nil
                }
                Button("Сохранить") {
                    viewModel.renameFolder()
                }
                .disabled(viewModel.newFolderName.isEmpty)
            }
            .fileImporter(
                isPresented: $viewModel.showFileImporter,
                allowedContentTypes: [.data],
                allowsMultipleSelection: false,
                onCompletion: viewModel.handleFileImport
            )
            .alert("Ошибка", isPresented: .constant(bookManager.errorMessage != nil)) {
                Button("OK") { bookManager.errorMessage = nil }
            } message: {
                Text(bookManager.errorMessage ?? "")
            }
            .confirmationDialog(
                "Удалить книгу?",
                isPresented: $viewModel.showDeleteConfirmation,
                titleVisibility: .visible
            ) {
                deleteDialogButtons
            } message: {
                if let book = viewModel.bookToDelete {
                    Text("\"\(book.title)\" будет удалена из библиотеки.")
                }
            }
            .sheet(isPresented: $viewModel.showAbout) { AboutView() }
            .sheet(isPresented: $viewModel.showSubscriptionSettings) {
                subscriptionSettingsSheet
            }
            .toast($viewModel.toast)
            .task {
                viewModel.setup(bookManager: bookManager, modelContext: modelContext)
                await bookManager.preloadCovers(for: viewModel.cachedBooks)
            }
            .onChange(of: bookManager.books) { _, _ in
                viewModel.onBooksChanged()
            }
            // Relay external-import toasts (from Share Sheet) into the view-local toast system
            .onChange(of: bookManager.importToast) { _, newToast in
                if let toast = newToast {
                    viewModel.toast = toast
                    bookManager.importToast = nil
                }
            }
            .onChange(of: viewModel.cachedBooks) { _, newBooks in
                Task { await bookManager.preloadCovers(for: newBooks) }
            }
    }
}

// MARK: - Toolbar & Sheets

private extension LibraryView {
    
    @ToolbarContentBuilder
    var libraryToolbar: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            Button {
                Haptics.light()
                viewModel.showAbout.toggle()
            } label: {
                Image(systemName: "info.circle")
                    .font(.title3)
            }
            .foregroundStyle(.primary)
        }
        
        ToolbarItemGroup(placement: .navigationBarTrailing) {
            Button { viewModel.showSubscriptionSettings.toggle() } label: {
                Label("Подписка", systemImage: subscriptionManager.isPro ? "crown.fill" : "crown")
                    .foregroundStyle(subscriptionManager.isPro ? .yellow : .primary)
            }
            
            Button { viewModel.showFileImporter = true } label: {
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
                            viewModel.showSubscriptionSettings = false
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
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                viewModel.deleteBook()
            }
        }
        Button("Отмена", role: .cancel) { viewModel.bookToDelete = nil }
    }
}

// MARK: - Preview

#Preview {
    LibraryView()
        .environment(BookManager(modelContainer: AiReaderApp.sharedModelContainer))
        .environment(RevenueCatSubscriptionManager.shared)
        .modelContainer(AiReaderApp.sharedModelContainer)
}
