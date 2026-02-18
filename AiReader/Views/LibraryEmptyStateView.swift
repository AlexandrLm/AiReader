import SwiftUI

// MARK: - LibraryEmptyStateView

struct LibraryEmptyStateView: View {
    let searchText: String
    let selectedFilter: LibraryFilter
    let selectedFolder: Folder?
    let onAddBook: () -> Void
    
    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            
            Image(systemName: "books.vertical")
                .font(.system(size: 60))
                .foregroundStyle(.secondary.opacity(0.5))
            
            emptyStateText
            
            if searchText.isEmpty && selectedFilter == .all {
                Button { onAddBook() } label: {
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
    private var emptyStateText: some View {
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
}
