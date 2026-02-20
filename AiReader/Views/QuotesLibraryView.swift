import SwiftUI
import SwiftData

@MainActor
struct QuotesLibraryView: View {
    @Query(sort: \SDSavedQuote.date, order: .reverse) private var allQuotes: [SDSavedQuote]
    @State private var searchText: String = ""
    @State private var selectedQuote: SDSavedQuote?
    
    var filteredQuotes: [SDSavedQuote] {
        if searchText.isEmpty {
            return allQuotes
        } else {
            return allQuotes.filter { $0.text.localizedCaseInsensitiveContains(searchText) || $0.bookTitle.localizedCaseInsensitiveContains(searchText) }
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Search Bar
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField("Поиск по цитатам...", text: $searchText)
                    .textFieldStyle(.plain)
            }
            .padding(10)
            .background(Color.primary.opacity(0.05))
            .cornerRadius(12)
            .padding()
            
            ScrollView {
                if filteredQuotes.isEmpty {
                    VStack(spacing: 20) {
                        Spacer().frame(height: 100)
                        Image(systemName: "quote.bubble")
                            .font(.system(size: 60))
                            .foregroundStyle(.secondary.opacity(0.5))
                        Text(searchText.isEmpty ? "У вас пока нет цитат" : "Ничего не найдено")
                            .font(.headline)
                        if searchText.isEmpty {
                            Text("Выделяйте текст в ридере, чтобы сохранять любимые мысли")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal)
                        }
                    }
                } else {
                    // Using LazyVStack for a clean list of cards as requested "красивого списка карточек" or Grid
                    // Request mentioned "Masonry Grid (плитки разного размера) или красивого списка карточек"
                    // I'll stick to a list of premium cards that look like mini-posters
                    LazyVStack(spacing: 20) {
                        ForEach(filteredQuotes) { quote in
                            QuoteMiniPoster(quote: quote)
                                .onTapGesture {
                                    selectedQuote = quote
                                }
                                .contextMenu {
                                    Button(role: .destructive) {
                                        deleteQuote(quote)
                                    } label: {
                                        Label("Удалить", systemImage: "trash")
                                    }
                                }
                        }
                    }
                    .padding()
                }
            }
        }
        .sheet(item: $selectedQuote) { quote in
            // Reusing existing QuotePreviewSheet
            // Note: QuotePreviewSheet expects String parameters and UIImage
            // I'll need to fetch the book cover if possible or Pass nil
            QuotePreviewSheet(
                quote: quote.text,
                bookTitle: quote.bookTitle,
                bookAuthor: quote.author,
                coverImage: nil,
                onDismiss: { selectedQuote = nil },
                existingQuote: quote // Pass the existing quote instead of treating it as new
            )
        }
    }
    
    private func deleteQuote(_ quote: SDSavedQuote) {
        // Find existing quote inside DB and remove it
        if let context = quote.modelContext {
            context.delete(quote)
            Haptics.success()
        }
    }
}

struct QuoteMiniPoster: View {
    let quote: SDSavedQuote
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "quote.opening")
                .font(.title)
                .foregroundStyle(.blue.opacity(0.6))
            
            Text(quote.text)
                .font(.system(.title3, design: .serif))
                .fontWeight(.medium)
                .foregroundStyle(.primary)
                .lineSpacing(4)
                .multilineTextAlignment(.leading)
            
            Divider()
                .background(Color.primary.opacity(0.1))
            
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(quote.author)
                        .font(.caption)
                        .fontWeight(.bold)
                        .foregroundStyle(.primary)
                    
                    Text(quote.bookTitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                
                Spacer()
                
                Text(quote.date.formatted(.dateTime.day().month()))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlass(cornerRadius: 20)
    }
}


