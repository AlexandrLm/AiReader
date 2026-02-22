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
                
                ScrollView {
                    LazyVStack(spacing: 12) {
                        if let currentIdx = currentChapterIndex, searchText.isEmpty {
                            currentChapterBanner(chapters[currentIdx])
                                .padding(.top, 4)
                        }
                        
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
                            .liquidGlass(cornerRadius: 24, highlightOpacity: 0.1)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 24)
                }
                .scrollIndicators(.hidden)
            }
            .presentationBackground(Color.clear)
            .navigationTitle("Содержание")
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Поиск главы...")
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
    
    private func currentChapterBanner(_ chapter: Chapter) -> some View {
        Button {
            Haptics.light()
            if let chapterIdx = chapters.firstIndex(where: { $0.id == chapter.id }) {
                onSelect(chapterIdx, chapter.startIndex)
            }
            dismiss()
        } label: {
            HStack(spacing: 16) {
                // Pulsing indicator
                ZStack {
                    Circle()
                        .fill(Color.blue.opacity(0.3))
                        .frame(width: 32, height: 32)
                        .scaleEffect(1.2)
                        .opacity(0.5)
                    Circle()
                        .fill(Color.blue)
                        .frame(width: 14, height: 14)
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("Текущая глава")
                        .font(.caption.bold())
                        .foregroundColor(theme.tintColor)
                        .textCase(.uppercase)
                    Text(chapter.title)
                        .font(.headline)
                        .foregroundColor(theme.textColor)
                        .lineLimit(1)
                }
                
                Spacer()
                
                Image(systemName: "arrow.right.circle.fill")
                    .font(.title2)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(theme.tintColor)
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 20)
            .liquidGlass(cornerRadius: 24, highlightOpacity: 0.25)
        }
        .buttonStyle(.plain)
    }
    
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
                // Chapter number badge
                Text("\(chapterNumber)")
                    .font(.footnote.bold())
                    .foregroundColor(isCurrent ? theme.backgroundColor : theme.secondaryTextColor)
                    .frame(width: 36, height: 36)
                    .background(
                        Circle()
                            .fill(isCurrent ? theme.tintColor : theme.textColor.opacity(0.08))
                    )
                
                VStack(alignment: .leading, spacing: 8) {
                    Text(chapter.title)
                        .font(isCurrent ? .headline : .body)
                        .foregroundColor(theme.textColor)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    
                    HStack(spacing: 8) {
                        if isCurrent && progress > 0 && progress < 1 {
                            HStack(spacing: 8) {
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(theme.textColor.opacity(0.05))
                                        .frame(width: 60, height: 4)
                                    Capsule()
                                        .fill(theme.tintColor.opacity(0.8))
                                        .frame(width: 60 * progress, height: 4)
                                }
                                
                                Text("\(Int(progress * 100))%")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundColor(theme.tintColor.opacity(0.9))
                                    .fixedSize()
                            }
                        } else if progress >= 1 {
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption)
                                Text("Прочитано")
                                    .font(.caption.bold())
                            }
                            .foregroundColor(.green.opacity(0.8)) // Keep green for done, but slightly muted
                        }
                        
                        if (isCurrent && progress > 0 && progress < 1 || progress >= 1) && translationProgress > 0 {
                            Text("•")
                                .font(.caption2)
                                .foregroundStyle(theme.secondaryTextColor)
                        }
                        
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

            .padding(.vertical, 16)
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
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
