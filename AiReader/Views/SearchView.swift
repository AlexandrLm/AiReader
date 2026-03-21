import SwiftUI
import Combine

struct SearchView: View {
    var viewModel: ReaderViewModel
    var theme: ReaderTheme
    var onDismiss: () -> Void
    
    @State private var searchText = ""
    @State private var searchResults: [SearchResult] = []
    @State private var groupedResults: [String: [SearchResult]] = [:]
    @State private var isSearching = false
    @State private var searchTask: Task<Void, Never>?
    @State private var searchSubject = PassthroughSubject<String, Never>()
    @FocusState private var isFocused: Bool
    
    private let defaultChapterName = "Без главы"
    
    struct SearchResult: Identifiable {
        let id = UUID()
        let paragraphIndex: Int
        let text: String
        let chapterTitle: String?
        let range: Range<String.Index>?
    }
    
    private var sortedChapters: [String] {
        // Сортируем главы по порядку появления в книге
        let chapters = groupedResults.keys.sorted { key1, key2 in
            let idx1 = groupedResults[key1]?.first?.paragraphIndex ?? 0
            let idx2 = groupedResults[key2]?.first?.paragraphIndex ?? 0
            return idx1 < idx2
        }
        return chapters
    }
    
    var body: some View {
        NavigationStack {
            contentView
                .navigationTitle("Поиск")
                .navigationBarTitleDisplayMode(.inline)
                .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Поиск по книге...")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            onDismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    
                    if !searchResults.isEmpty {
                        ToolbarItem(placement: .status) {
                            Text("Найдено: \(searchResults.count)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
        }
        .onChange(of: searchText) { _, newValue in
            if newValue.isEmpty {
                searchTask?.cancel()
                searchResults = []
                groupedResults = [:]
                isSearching = false
            } else {
                searchSubject.send(newValue)
            }
        }
        .onReceive(searchSubject.debounce(for: .milliseconds(150), scheduler: RunLoop.main)) { _ in
            performSearch()
        }
        .onAppear {
            isFocused = true
        }
        .onDisappear {
            searchTask?.cancel()
        }
    }
    
// MARK: - Content
    
    // MARK: - Content
    
    @ViewBuilder
    private var contentView: some View {
        ZStack {
            theme.backgroundColor.ignoresSafeArea()
            
            if isSearching {
                VStack(spacing: 12) {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: theme.tintColor))
                        .scaleEffect(1.2)
                    Text("Поиск...")
                        .font(.caption)
                        .foregroundColor(theme.textColor.opacity(0.5))
                }
            } else if searchResults.isEmpty && !searchText.isEmpty {
                emptyResultsView
            } else if searchResults.isEmpty {
                initialStateView
            } else {
                resultsListView
            }
        }
    }
    
    private var emptyResultsView: some View {
        VStack(spacing: 16) {
            Image(systemName: "text.magnifyingglass")
                .font(.system(size: 48))
                .foregroundColor(theme.textColor.opacity(0.2))
            
            Text("Ничего не найдено")
                .font(.headline)
                .foregroundColor(theme.textColor.opacity(0.6))
            
            Text("Попробуйте изменить запрос")
                .font(.subheadline)
                .foregroundColor(theme.textColor.opacity(0.4))
        }
        .transition(.opacity)
    }
    
    private var initialStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "text.book.closed")
                .font(.system(size: 48))
                .foregroundColor(theme.textColor.opacity(0.2))
            
            Text("Поиск по книге")
                .font(.headline)
                .foregroundColor(theme.textColor.opacity(0.6))
            
            Text("Введите слово или фразу")
                .font(.subheadline)
                .foregroundColor(theme.textColor.opacity(0.4))
        }
    }
    
    private var resultsListView: some View {
        List {
            ForEach(sortedChapters, id: \.self) { chapter in
                Section {
                    if let results = groupedResults[chapter] {
                        ForEach(results) { result in
                            resultRow(result)
                        }
                    }
                } header: {
                    HStack {
                        Image(systemName: "book.pages")
                            .font(.caption2)
                        Text(chapter)
                            .font(.caption)
                            .fontWeight(.semibold)
                        
                        Spacer()
                        
                        if let count = groupedResults[chapter]?.count {
                            Text("\(count)")
                                .font(.caption2)
                                .foregroundColor(theme.textColor.opacity(0.5))
                        }
                    }
                    .foregroundColor(theme.tintColor)
                    .padding(.vertical, 4)
                }
                .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
    
    private func resultRow(_ result: SearchResult) -> some View {
        Button(action: {
            Haptics.light()
            viewModel.searchQuery = searchText
            viewModel.currentVisibleIndex = result.paragraphIndex
            onDismiss()
        }) {
            HStack(alignment: .top, spacing: 12) {
                // Индикатор позиции
                VStack {
                    Circle()
                        .fill(theme.tintColor.opacity(0.2))
                        .frame(width: 8, height: 8)
                    Rectangle()
                        .fill(theme.tintColor.opacity(0.1))
                        .frame(width: 2)
                }
                .frame(width: 8)
                
                VStack(alignment: .leading, spacing: 6) {
                    highlightedText(for: result)
                        .font(.subheadline)
                        .foregroundColor(theme.textColor)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    
                    // Номер параграфа
                    Text("§\(result.paragraphIndex + 1)")
                        .font(.caption2)
                        .foregroundColor(theme.textColor.opacity(0.4))
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(theme.textColor.opacity(0.3))
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .liquidGlass(cornerRadius: 12, highlightOpacity: 0.1)
        }
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
    
    // MARK: - Helpers
    
    private func highlightedText(for result: SearchResult) -> Text {
        guard let range = result.range else { return Text(result.text) }
        
        let prefix = String(result.text[..<range.lowerBound])
        let match = String(result.text[range])
        let suffix = String(result.text[range.upperBound...])
        
        var attributed = AttributedString(prefix)
        attributed.foregroundColor = theme.textColor.opacity(0.7)
        
        var matchAttr = AttributedString(match)
        matchAttr.font = .body.bold()
        matchAttr.foregroundColor = theme.tintColor
        
        var suffixAttr = AttributedString(suffix)
        suffixAttr.foregroundColor = theme.textColor.opacity(0.7)
        
        attributed.append(matchAttr)
        attributed.append(suffixAttr)
        
        return Text(attributed)
    }
    
    private func performSearch() {
        // Поиск от 1 символа для иероглифических языков
        guard !searchText.isEmpty, let content = viewModel.bookContent else { return }
        
        // Отменяем предыдущий поиск
        searchTask?.cancel()
        
        isSearching = true
        
        searchTask = Task {
            guard !Task.isCancelled else { return }
            
            let query = searchText.lowercased()
            var results: [SearchResult] = []
            var grouped: [String: [SearchResult]] = [:]
            
            let maxResults = 100
            
            for (index, paragraph) in content.paragraphs.enumerated() {
                guard !Task.isCancelled else { return }
                
                if paragraph.type == .text || paragraph.type == .subtitle {
                    if let range = paragraph.content.localizedStandardRange(of: query) {
                        
                        let chapter = content.chapters.last { $0.startIndex <= index }?.title ?? defaultChapterName
                        
                        let text = paragraph.content
                        
                        // Расширенный сниппет для лучшего контекста
                        let startOffset = text.distance(from: text.startIndex, to: range.lowerBound)
                        let endOffset = text.distance(from: text.startIndex, to: range.upperBound)
                        
                        let snippetStart = text.index(text.startIndex, offsetBy: max(0, startOffset - 40))
                        let snippetEnd = text.index(text.startIndex, offsetBy: min(text.count, endOffset + 40))
                        
                        var snippet = String(text[snippetStart..<snippetEnd])
                        
                        // Добавляем многоточия только если обрезали текст
                        if startOffset > 40 { snippet = "…" + snippet }
                        if text.count - endOffset > 40 { snippet = snippet + "…" }
                        
                        let snippetRange = snippet.localizedStandardRange(of: query)
                        
                        let result = SearchResult(
                            paragraphIndex: index,
                            text: snippet,
                            chapterTitle: chapter,
                            range: snippetRange
                        )
                        
                        results.append(result)
                        grouped[chapter, default: []].append(result)
                        
                        if results.count >= maxResults { break }
                    }
                }
            }
            
            guard !Task.isCancelled else { return }
            
            await MainActor.run {
                withAnimation(.easeOut(duration: 0.2)) {
                    self.searchResults = results
                    self.groupedResults = grouped
                    self.isSearching = false
                }
            }
        }
    }
}
