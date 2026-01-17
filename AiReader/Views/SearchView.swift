import SwiftUI

struct SearchView: View {
    @ObservedObject var viewModel: ReaderViewModel
    var theme: ReaderTheme
    var onDismiss: () -> Void
    
    @State private var searchText = ""
    @State private var searchResults: [SearchResult] = []
    @State private var isSearching = false
    @FocusState private var isFocused: Bool
    
    struct SearchResult: Identifiable {
        let id = UUID()
        let paragraphIndex: Int
        let text: String
        let chapterTitle: String?
        let range: Range<String.Index>?
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Search Bar
                HStack {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(theme.textColor.opacity(0.5))
                        
                        TextField("Поиск по книге", text: $searchText)
                            .foregroundColor(theme.textColor)
                            .focused($isFocused)
                            .submitLabel(.search)
                            .onSubmit {
                                performSearch()
                            }
                            .onChange(of: searchText) { _, newValue in
                                if newValue.isEmpty {
                                    searchResults = []
                                } else {
                                    performSearch()
                                }
                            }
                        
                        if !searchText.isEmpty {
                            Button(action: {
                                searchText = ""
                                searchResults = []
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(theme.textColor.opacity(0.5))
                            }
                        }
                    }
                    .padding(10)
                    .background(theme.textColor.opacity(0.08))
                    .cornerRadius(10)
                }
                .padding()
                .background(theme.backgroundColor)
                
                // Content
                ZStack {
                    theme.backgroundColor.ignoresSafeArea()
                    
                    if isSearching {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: theme.textColor))
                    } else if searchResults.isEmpty && !searchText.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "text.magnifyingglass")
                                .font(.system(size: 40))
                                .foregroundColor(theme.textColor.opacity(0.3))
                            Text("Ничего не найдено")
                                .foregroundColor(theme.textColor.opacity(0.5))
                        }
                    } else if searchResults.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 40))
                                .foregroundColor(theme.textColor.opacity(0.3))
                            Text("Введите текст для поиска")
                                .foregroundColor(theme.textColor.opacity(0.5))
                        }
                    } else {
                        List {
                            ForEach(searchResults) { result in
                                Button(action: {
                                    viewModel.navigateToParagraph(result.paragraphIndex, isPagedMode: false) // Assuming scroll mode for simplicity or unified nav
                                    // Actually ReaderViewModel handles current index, so paged mode check inside navigateToParagraph handles it.
                                    // But wait, navigateToParagraph signature: (index: Int, isPagedMode: Bool)
                                    // I should probably check settings or just pass current mode.
                                    // For now, let's use the current mode from viewModel if accessible or just force recalculation.
                                    // Better: The closure calls viewModel.navigateToParagraph.
                                    // The parent view will handle dismissing logic if needed, but here we just navigate.
                                    
                                    // NOTE: We need to know if we are in Paged mode to navigate correctly.
                                    // However, `navigateToParagraph` inside ViewModel handles scrollTarget or page index depending on flag.
                                    // We'll trust the parent to pass the correct flag or handle it.
                                    // Actually, let's just use `onDismiss` and pass the index back or directly manipulate viewModel.
                                    
                                    // Let's modify architecture slightly: 
                                    // We call a closure or use viewModel directly. 
                                    // To be safe regarding 'isPagedMode', we can just set currentVisibleIndex and let the view react.
                                    
                                    viewModel.currentVisibleIndex = result.paragraphIndex
                                    onDismiss()
                                }) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        if let chapter = result.chapterTitle {
                                            Text(chapter)
                                                .font(.caption)
                                                .foregroundColor(theme.tintColor)
                                                .fontWeight(.medium)
                                        }
                                        
                                        highlightedText(for: result)
                                            .font(.subheadline)
                                            .foregroundColor(theme.textColor)
                                            .lineLimit(3)
                                            .multilineTextAlignment(.leading)
                                    }
                                    .padding(.vertical, 4)
                                }
                                .listRowBackground(Color.clear)
                                .listRowSeparatorTint(theme.textColor.opacity(0.1))
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                    }
                }
            }
            .navigationBarHidden(true)
        }
        .onAppear {
            isFocused = true
        }
    }
    
    private func highlightedText(for result: SearchResult) -> Text {
        guard let range = result.range else { return Text(result.text) }
        
        // Simple highlighting logic
        // Since Text view doesn't support AttributedString easy ranges without iOS 15+ AttributedString, 
        // we can construct it.
        
        // Let's use simple logic: Pre + Bold Match + Post
        // Note: Range is in the result.text context.
        
        let prefix = result.text[..<range.lowerBound]
        let match = result.text[range]
        let suffix = result.text[range.upperBound...]
        
        return Text(prefix) + Text(match).fontWeight(.heavy).foregroundColor(theme.tintColor) + Text(suffix)
    }
    
    private func performSearch() {
        guard !searchText.isEmpty, searchText.count >= 2, let content = viewModel.bookContent else { return }
        
        isSearching = true
        
        // Perform search in background to not freeze UI
        Task {
            let query = searchText.lowercased()
            var results: [SearchResult] = []
            
            // Limit results to avoid overload
            let maxResults = 50
            
            // We can search efficiently
            for (index, paragraph) in content.paragraphs.enumerated() {
                if paragraph.type == .text || paragraph.type == .subtitle {
                    if let range = paragraph.content.localizedStandardRange(of: query) {
                        
                        // Find chapter
                        let chapter = content.chapters.last { $0.startIndex <= index }?.title
                        
                        // Create shorter preview snippet around the match
                        let text = paragraph.content
                        let matchRange = range
                        
                        // Snippet logic
                        let startOffset = text.distance(from: text.startIndex, to: matchRange.lowerBound)
                        let endOffset = text.distance(from: text.startIndex, to: matchRange.upperBound)
                        
                        let snippetStart = text.index(text.startIndex, offsetBy: max(0, startOffset - 30))
                        let snippetEnd = text.index(text.startIndex, offsetBy: min(text.count, endOffset + 30))
                        
                        let snippet = String(text[snippetStart..<snippetEnd])
                        
                        // Re-find range in snippet for highlighting
                        let snippetRange = snippet.localizedStandardRange(of: query)
                        
                        results.append(SearchResult(
                            paragraphIndex: index,
                            text: "..." + snippet + "...",
                            chapterTitle: chapter,
                            range: snippetRange
                        ))
                        
                        if results.count >= maxResults { break }
                    }
                }
            }
            
            await MainActor.run {
                self.searchResults = results
                self.isSearching = false
            }
        }
    }
}
