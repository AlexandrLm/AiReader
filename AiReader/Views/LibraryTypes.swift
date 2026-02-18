import SwiftUI
import UniformTypeIdentifiers

// MARK: - FolderDropDelegate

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

// MARK: - Library Enums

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
