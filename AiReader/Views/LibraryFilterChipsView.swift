import SwiftUI
import UniformTypeIdentifiers

// MARK: - LibraryFilterChipsView

struct LibraryFilterChipsView: View {
    @Binding var selectedFilter: LibraryFilter
    @Binding var selectedFolder: Folder?
    @Binding var draggingItemId: String?
    let folders: [Folder]
    var onCreateFolder: () -> Void
    var onRenameFolder: (Folder) -> Void
    var onDeleteFolder: (Folder) -> Void
    var onMoveFolder: (IndexSet, Int) -> Void
    var foldersBinding: Binding<[Folder]>
    
    var body: some View {
        VStack(spacing: 0) {
            filterRow
            folderRow
        }
    }
    
    // MARK: - Filter Row
    
    private var filterRow: some View {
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
    }
    
    // MARK: - Folder Row
    
    private var folderRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                newFolderButton
                allFoldersButton
                
                ForEach(folders) { folder in
                    folderChip(folder)
                }
            }
            .padding(.horizontal)
        }
    }
    
    // MARK: - Folder Chips
    
    private var newFolderButton: some View {
        Button {
            Haptics.selection()
            onCreateFolder()
        } label: {
            Image(systemName: "plus")
                .font(.system(.caption, design: .rounded))
                .fontWeight(.bold)
                .padding(10)
                .background(
                    Circle()
                        .fill(Color.secondary.opacity(0.1))
                )
        }
        .buttonStyle(.plain)
    }
    
    private var allFoldersButton: some View {
        Button {
            Haptics.selection()
            withAnimation { selectedFolder = nil }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "tray.full")
                    .font(.caption)
                Text("Все")
            }
            .font(.system(.caption, design: .rounded))
            .fontWeight(selectedFolder == nil ? .bold : .medium)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(selectedFolder == nil ? Color.blue.opacity(0.15) : Color.primary.opacity(0.04))
            )
        }
        .buttonStyle(.plain)
    }
    
    private func folderChip(_ folder: Folder) -> some View {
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
                    .font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 5)
                    .background(Color.primary.opacity(0.1))
                    .clipShape(Capsule())
            }
            .font(.system(.caption, design: .rounded))
            .fontWeight(selectedFolder?.id == folder.id ? .bold : .medium)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(selectedFolder?.id == folder.id ? Color.blue.opacity(0.15) : Color.primary.opacity(0.04))
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                onRenameFolder(folder)
            } label: {
                Label("Переименовать", systemImage: "pencil")
            }
            
            Button(role: .destructive) {
                onDeleteFolder(folder)
            } label: {
                Label("Удалить папку", systemImage: "trash")
            }
        }
        .onDrag {
            draggingItemId = folder.id.uuidString
            return NSItemProvider(object: folder.id.uuidString as NSString)
        }
        .onDrop(of: [.text], delegate: FolderDropDelegate(item: folder, items: foldersBinding, draggingItemId: $draggingItemId, onMove: onMoveFolder))
    }
}
