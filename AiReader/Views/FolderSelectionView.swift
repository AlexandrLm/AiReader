import SwiftUI

struct FolderSelectionView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var bookManager: BookManager
    
    let book: Book
    
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        selectFolder(nil)
                    } label: {
                        HStack {
                            Label("Без папки", systemImage: "tray")
                                .foregroundColor(.primary)
                            Spacer()
                            if book.folderId == nil {
                                Image(systemName: "checkmark")
                                    .foregroundColor(.blue)
                            }
                        }
                    }
                }
                
                Section("Мои папки") {
                    if bookManager.folders.isEmpty {
                        Text("У вас пока нет папок")
                            .foregroundColor(.secondary)
                            .italic()
                    } else {
                        ForEach(bookManager.folders) { folder in
                            Button {
                                selectFolder(folder)
                            } label: {
                                HStack {
                                    Label(folder.name, systemImage: "folder")
                                        .foregroundColor(.primary)
                                    Spacer()
                                    if book.folderId == folder.id {
                                        Image(systemName: "checkmark")
                                            .foregroundColor(.blue)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Переместить")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
    
    private func selectFolder(_ folder: Folder?) {
        Task {
            await bookManager.moveBook(book, to: folder)
            dismiss()
        }
    }
}
