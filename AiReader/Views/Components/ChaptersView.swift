import SwiftUI

struct ChaptersView: View {
    let chapters: [Chapter]
    let currentParagraphIndex: Int
    let totalParagraphs: Int
    /// Translation progress by chapter index (0.0 - 1.0)
    var translationProgress: [Int: Double] = [:]
    let theme: ReaderTheme
    /// Callback with (chapterIndex, paragraphIndex) for smart navigation
    let onSelect: (Int, Int) -> Void
    
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var scrollToCurrentChapter = false
    
    private var filteredChapters: [(index: Int, chapter: Chapter)] {
        let indexed = chapters.enumerated().map { (index: $0.offset, chapter: $0.element) }
        if searchText.isEmpty {
            return indexed
        }
        return indexed.filter { $0.chapter.title.localizedCaseInsensitiveContains(searchText) }
    }
    
    private var currentChapterIndex: Int? {
        chapters.indices.last { idx in
            let chapter = chapters[idx]
            let nextStart = idx + 1 < chapters.count ? chapters[idx + 1].startIndex : totalParagraphs
            return currentParagraphIndex >= chapter.startIndex && currentParagraphIndex < nextStart
        }
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                // Background matching the reading theme
                theme.backgroundColor.ignoresSafeArea()
                
                // Subtle glass effect overlay similar to Glossary
                LinearGradient(
                    colors: [theme.tintColor.opacity(0.05), .clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            if filteredChapters.isEmpty {
                                if searchText.isEmpty {
                                    emptyStateView
                                } else {
                                    noResultsView
                                }
                            } else {
                                VStack(spacing: 0) {
                                    ForEach(filteredChapters, id: \.chapter.id) { idx, chapter in
                                        let nextChapterStart = idx + 1 < chapters.count
                                            ? chapters[idx + 1].startIndex
                                            : totalParagraphs
                                        let isCurrent = isCurrentChapter(chapter, nextStart: nextChapterStart)
                                        let progress = calculateProgress(chapter, nextStart: nextChapterStart)
                                        
                                        ChapterRow(
                                            chapter: chapter,
                                            chapterNumber: idx + 1,
                                            isCurrent: isCurrent,
                                            progress: progress,
                                            translationProgress: translationProgress[idx] ?? 0,
                                            theme: theme,
                                            onSelect: {
                                                Haptics.light()
                                                onSelect(idx, chapter.startIndex)
                                                dismiss()
                                            }
                                        )
                                        .id(chapter.id)
                                        
                                        if idx < filteredChapters.count - 1 {
                                            Divider()
                                                .padding(.leading, 68) // Allign with text
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 24)
                    }
                    .scrollIndicators(.hidden)
                    .onAppear {
                        // Smooth scroll to current chapter on open
                        if let currentIndex = currentChapterIndex, currentIndex < chapters.count {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                withAnimation {
                                    proxy.scrollTo(chapters[currentIndex].id, anchor: .center)
                                }
                            }
                        }
                    }
                }
            }
            .presentationBackground(Color.clear)
            .navigationTitle("Содержание")
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .searchable(text: $searchText, prompt: "Поиск главы...")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(theme.secondaryTextColor)
                    }
                }
            }
            .background(Color.clear)
            .environment(\.colorScheme, theme.colorScheme)
        }
    }
    
// MARK: - Subviews
    
    // Removed currentChapterBanner
    
    private var noResultsView: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 40))
                .foregroundStyle(theme.secondaryTextColor.opacity(0.5))
            Text("Главы не найдены")
                .font(.headline)
                .foregroundColor(theme.secondaryTextColor)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
        .liquidGlass(cornerRadius: 24)
    }
    
    private func isCurrentChapter(_ chapter: Chapter, nextStart: Int) -> Bool {
        return currentParagraphIndex >= chapter.startIndex &&
               currentParagraphIndex < nextStart
    }
    
    private func calculateProgress(_ chapter: Chapter, nextStart: Int) -> Double {
        let chapterLength = nextStart - chapter.startIndex
        guard chapterLength > 0 else { return 0 }
        
        if currentParagraphIndex < chapter.startIndex {
            return 0
        } else if currentParagraphIndex >= nextStart {
            return 1
        } else {
            return Double(currentParagraphIndex - chapter.startIndex) / Double(chapterLength)
        }
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "list.bullet")
                .font(.system(size: 50))
                .foregroundStyle(theme.secondaryTextColor)
            Text("Содержание отсутствует")
                .font(.headline)
                .foregroundColor(theme.secondaryTextColor)
            Text("Эта книга не содержит глав")
                .font(.subheadline)
                .foregroundColor(theme.secondaryTextColor.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
        .liquidGlass(cornerRadius: 24)
    }
}

struct ChapterRow: View {
    let chapter: Chapter
    let chapterNumber: Int
    let isCurrent: Bool
    let progress: Double
    let translationProgress: Double
    let theme: ReaderTheme
    let onSelect: () -> Void
    
    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 16) {
                // Compact Circular Progress / Chapter Number Badge
                ZStack {
                    if isCurrent {
                        Circle()
                            .stroke(theme.tintColor.opacity(0.2), lineWidth: 3)
                        
                        Circle()
                            .trim(from: 0, to: CGFloat(progress))
                            .stroke(theme.tintColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.spring(response: 0.5, dampingFraction: 0.8), value: progress)
                    } else if progress >= 1 {
                        // Fully read chapter gets a green background
                        Circle()
                            .fill(Color.green.opacity(0.15))
                    } else {
                        // Unread and not current
                        Circle()
                            .fill(theme.textColor.opacity(0.05))
                    }
                    
                    Text("\(chapterNumber)")
                        .font(.footnote.weight(isCurrent ? .bold : .medium))
                        .monospacedDigit()
                        .foregroundColor(isCurrent ? theme.tintColor : (progress >= 1 ? .green : theme.secondaryTextColor))
                }
                .frame(width: 38, height: 38)
                
                VStack(alignment: .leading, spacing: 8) {
                    Text(chapter.title)
                        .font(isCurrent ? .headline : .body)
                        .foregroundColor(theme.textColor)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    
                    HStack(spacing: 8) {
                        // Progress line removed (handled by ring)
                        // Read text removed (handled by green circle)
                        
                        // Translation progress indicator
                        if translationProgress > 0 {
                            HStack(spacing: 6) {
                                Image(systemName: "globe")
                                    .font(.system(size: 10))
                                if translationProgress >= 1 {
                                    Text("Переведено")
                                        .font(.system(size: 10, weight: .bold))
                                        .textCase(.uppercase)
                                } else {
                                    ProgressView(value: translationProgress)
                                        .tint(.purple)
                                        .frame(maxWidth: 40)
                                    Text("\(Int(translationProgress * 100))%")
                                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                                }
                            }
                            .foregroundColor(.purple.opacity(0.8))
                        }
                    }
                    .padding(.top, 2)
                }
                
                Spacer()
            }
            .padding(.vertical, 10) // More compact vertical padding
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
            .background(isCurrent ? theme.tintColor.opacity(0.08) : Color.clear) // Subtle highlight for current chapter
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(chapter.title)")
        .accessibilityHint(isCurrent ? "Текущая глава, прогресс \(Int(progress * 100)) процентов" : progress >= 1 ? "Прочитано" : "Нажмите чтобы перейти")
    }
}

#Preview("With Chapters") {
    ChaptersView(
        chapters: [
            Chapter(id: UUID(), title: "Глава 1: Начало", startIndex: 0),
            Chapter(id: UUID(), title: "Глава 2: Развитие сюжета", startIndex: 50),
            Chapter(id: UUID(), title: "Глава 3: Кульминация", startIndex: 100),
            Chapter(id: UUID(), title: "Глава 4: Развязка", startIndex: 150)
        ],
        currentParagraphIndex: 75,
        totalParagraphs: 200,
        translationProgress: [0: 1.0, 1: 0.6, 2: 0.2],
        theme: .dark,
        onSelect: { _, _ in }
    )
}

#Preview("Empty") {
    ChaptersView(
        chapters: [],
        currentParagraphIndex: 0,
        totalParagraphs: 100,
        theme: .paper,
        onSelect: { _, _ in }
    )
}
