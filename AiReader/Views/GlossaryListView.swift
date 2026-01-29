import SwiftUI
import SwiftData

struct GlossaryListView: View {
    let bookId: UUID
    let theme: ReaderTheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    
    @Query private var glossaryItems: [GlossaryItem]
    
    // We filter in the list because @Query with dynamic predicate is tricky in init
    // Or we can use a custom init to set up the predicate.
    // Let's use the init approach for better performance.
    
    init(bookId: UUID, theme: ReaderTheme) {
        self.bookId = bookId
        self.theme = theme
        
        // Filter glossary items for this specific book
        let id = bookId
        _glossaryItems = Query(filter: #Predicate<GlossaryItem> { item in
            item.bookId == id
        }, sort: \.term)
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                theme.backgroundColor.ignoresSafeArea()
                
                if glossaryItems.isEmpty {
                    emptyState
                } else {
                    List {
                        ForEach(glossaryItems) { item in
                            GlossaryRow(item: item, theme: theme)
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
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
                        Image(systemName: "xmark.circle.fill")
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(theme.secondaryTextColor)
                            .font(.system(size: 28))
                    }
                }
            }
        }
    }
    
    private var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "book.closed")
                .font(.system(size: 60))
                .foregroundStyle(theme.tintColor.opacity(0.5))
            
            Text("Глоссарий пуст")
                .font(.title3)
                .fontWeight(.medium)
                .foregroundStyle(theme.textColor)
            
            Text("Выделяйте слова в тексте и нажимайте\n«В глоссарий», чтобы добавить их сюда")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(theme.secondaryTextColor)
                .padding(.horizontal)
        }
    }
    
    private func deleteItems(offsets: IndexSet) {
        withAnimation {
            for index in offsets {
                modelContext.delete(glossaryItems[index])
            }
            // Note: TranslationManager listens to SwiftData changes or needs manual update?
            // SwiftData auto-syncs, but TranslationManager caches terms. 
            // We might need to notify TranslationManager or let it rely on its load method if called often.
            // Ideally TranslationManager should observe changes, but for now simple deletion is enough.
            // The ReaderView will likely reload or re-query if needed.
        }
    }
}

struct GlossaryRow: View {
    let item: GlossaryItem
    let theme: ReaderTheme
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.term)
                    .font(.headline)
                    .foregroundStyle(theme.textColor)
                
                HStack(spacing: 6) {
                    Image(systemName: "arrow.right")
                        .font(.caption2)
                        .foregroundStyle(theme.secondaryTextColor)
                    Text(item.translation)
                        .font(.body)
                        .foregroundStyle(theme.tintColor)
                }
            }
            
            Spacer()
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(theme.textColor.opacity(0.05))
        )
    }
}
