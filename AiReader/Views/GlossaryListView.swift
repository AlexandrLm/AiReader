import SwiftUI
import SwiftData
import os

struct GlossaryListView: View {
    let bookId: UUID
    let theme: ReaderTheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    
    @Query private var glossaryItems: [GlossaryItem]
    
    @State private var itemToEdit: GlossaryItem?
    @State private var editTranslation: String = ""
    @State private var showEditAlert = false
    
    init(bookId: UUID, theme: ReaderTheme) {
        self.bookId = bookId
        self.theme = theme
        
        let id = bookId
        _glossaryItems = Query(filter: #Predicate<GlossaryItem> { item in
            item.bookId == id
        }, sort: \.term)
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                // Premium background
                theme.backgroundColor.ignoresSafeArea()
                
                // Subtle glass effect overlay
                LinearGradient(
                    colors: [theme.tintColor.opacity(0.05), .clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                
                if glossaryItems.isEmpty {
                    emptyState
                } else {
                    List {
                        ForEach(glossaryItems) { item in
                            GlossaryRow(item: item, theme: theme) {
                                startEditing(item)
                            }
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                        }
                        .onDelete(perform: deleteItems)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Глоссарий")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(theme.secondaryTextColor)
                    }
                }
            }
            .alert("Изменить перевод", isPresented: $showEditAlert) {
                TextField("Перевод", text: $editTranslation)
                Button("Отмена", role: .cancel) { }
                Button("Сохранить") {
                    saveEdit()
                }
            } message: {
                if let item = itemToEdit {
                    Text("Введите новый перевод для «\(item.term)»")
                }
            }
        }
    }
    
    private var emptyState: some View {
        VStack(spacing: 24) {
            ZStack {
                Circle()
                    .fill(theme.tintColor.opacity(0.1))
                    .frame(width: 120, height: 120)
                
                Image(systemName: "book.pages")
                    .font(.system(size: 50))
                    .foregroundStyle(theme.tintColor)
            }
            
            VStack(spacing: 8) {
                Text("Глоссарий пуст")
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundStyle(theme.textColor)
                
                Text("Выделяйте слова в тексте и нажимайте\n«В глоссарий», чтобы добавить их сюда")
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(theme.secondaryTextColor)
                    .padding(.horizontal, 40)
            }
        }
    }
    
    private func startEditing(_ item: GlossaryItem) {
        itemToEdit = item
        editTranslation = item.translation
        showEditAlert = true
    }
    
    private func saveEdit() {
        guard let item = itemToEdit else { return }
        item.translation = editTranslation
        do {
            try modelContext.save()
        } catch {
            Log.error("Failed to save glossary edit: \(error.localizedDescription)", category: Log.database)
        }
        Haptics.success()
    }
    
    private func deleteItems(offsets: IndexSet) {
        withAnimation {
            for index in offsets {
                modelContext.delete(glossaryItems[index])
            }
            do {
                try modelContext.save()
            } catch {
                Log.error("Failed to save after deleting glossary items: \(error.localizedDescription)", category: Log.database)
            }
        }
    }
}

struct GlossaryRow: View {
    let item: GlossaryItem
    let theme: ReaderTheme
    let onEdit: () -> Void
    
    var body: some View {
        Button(action: onEdit) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.term)
                        .font(.headline)
                        .foregroundStyle(theme.textColor)
                    
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.right.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(theme.tintColor.opacity(0.6))
                        
                        Text(item.translation)
                            .font(.body)
                            .fontWeight(.medium)
                            .foregroundStyle(theme.tintColor)
                    }
                }
                
                Spacer()
                
                Image(systemName: "pencil.circle.fill")
                    .font(.system(size: 22))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(theme.tintColor.opacity(0.4))
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 20)
            .background {
                RoundedRectangle(cornerRadius: 20)
                    .fill(theme.textColor.opacity(0.04))
                    .overlay {
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(theme.textColor.opacity(0.06), lineWidth: 1)
                    }
            }
        }
        .buttonStyle(.plain)
    }
}
