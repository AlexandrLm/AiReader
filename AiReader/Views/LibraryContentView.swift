import SwiftUI

// MARK: - LibraryContentView

struct LibraryContentView: View {
    let books: [Book]
    let recentlyReadBook: Book?
    let viewMode: LibraryViewMode
    let sectionTitle: String
    @Binding var sortOption: LibrarySortOption
    var onToggleViewMode: () -> Void
    var onToggleFinished: (Book) -> Void
    var onMoveToFolder: (Book) -> Void
    var onEdit: (Book) -> Void
    var onDelete: (Book) -> Void
    var onAddBook: () -> Void
    let searchText: String
    let selectedFilter: LibraryFilter
    let selectedFolder: Folder?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader
            
            if books.isEmpty {
                LibraryEmptyStateView(
                    searchText: searchText,
                    selectedFilter: selectedFilter,
                    selectedFolder: selectedFolder,
                    onAddBook: onAddBook
                )
            } else {
                booksContent
            }
        }
    }
    
    // MARK: - Section Header
    
    private var sectionHeader: some View {
        HStack(spacing: 16) {
            Text(sectionTitle)
                .font(.title2)
                .fontWeight(.bold)
            
            Spacer()
            
            HStack(spacing: 8) {
                Button {
                    Haptics.selection()
                    onToggleViewMode()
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
    
    // MARK: - Books Content
    
    @ViewBuilder
    private var booksContent: some View {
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
    
    // MARK: - Book Items
    
    @ViewBuilder
    private func bookItem(_ book: Book) -> some View {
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
    private func bookGridItem(_ book: Book) -> some View {
        let isRecent = book.id == recentlyReadBook?.id
        NavigationLink(destination: ReaderView(book: book)) {
            BookGridItem(book: book, showContinueBadge: isRecent)
        }
        .buttonStyle(ScaleButtonStyle())
        .contextMenu {
            bookContextMenu(book)
        }
    }
    
    // MARK: - Context Menu
    
    @ViewBuilder
    private func bookContextMenu(_ book: Book) -> some View {
        Button {
            Haptics.light()
            onToggleFinished(book)
        } label: {
            Label(
                book.isFinished ? "Отметить непрочитанной" : "Отметить прочитанной",
                systemImage: book.isFinished ? "book.closed" : "checkmark.circle"
            )
        }
        
        Button {
            onMoveToFolder(book)
        } label: {
            Label("В папку...", systemImage: "folder.badge.plus")
        }
        
        Button {
            onEdit(book)
        } label: {
            Label("Редактировать", systemImage: "pencil")
        }
        
        Button(role: .destructive) {
            Haptics.medium()
            onDelete(book)
        } label: {
            Label("Удалить", systemImage: "trash")
        }
    }
}
