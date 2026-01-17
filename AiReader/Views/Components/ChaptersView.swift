import SwiftUI

struct ChaptersView: View {
    let chapters: [Chapter]
    let currentParagraphIndex: Int
    let totalParagraphs: Int
    /// Translation progress by chapter index (0.0 - 1.0)
    var translationProgress: [Int: Double] = [:]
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
        NavigationView {
            VStack(spacing: 0) {
                // Search bar
                if chapters.count > 5 {
                    searchBar
                }
                
                // Quick jump to current chapter
                if let currentIdx = currentChapterIndex, searchText.isEmpty {
                    currentChapterBanner(chapters[currentIdx])
                }
                
                // Chapters list
                List {
                    if filteredChapters.isEmpty {
                        if searchText.isEmpty {
                            emptyStateView
                        } else {
                            noResultsView
                        }
                    } else {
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
                                onSelect: {
                                    Haptics.light()
                                    onSelect(idx, chapter.startIndex)
                                    dismiss()
                                }
                            )
                            .id(chapter.id)
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
            .navigationTitle("Содержание")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }
    
    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
            
            TextField("Поиск главы...", text: $searchText)
                .autocorrectionDisabled()
            
            if !searchText.isEmpty {
                Button {
                    withAnimation { searchText = "" }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(10)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .cornerRadius(10)
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
    
    private func currentChapterBanner(_ chapter: Chapter) -> some View {
        Button {
            Haptics.light()
            if let chapterIdx = chapters.firstIndex(where: { $0.id == chapter.id }) {
                onSelect(chapterIdx, chapter.startIndex)
            }
            dismiss()
        } label: {
            HStack(spacing: 12) {
                // Pulsing indicator
                ZStack {
                    Circle()
                        .fill(Color.blue.opacity(0.3))
                        .frame(width: 24, height: 24)
                        .scaleEffect(1.2)
                        .opacity(0.5)
                    Circle()
                        .fill(Color.blue)
                        .frame(width: 12, height: 12)
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("Текущая глава")
                        .font(.caption)
                        .foregroundColor(.blue)
                    Text(chapter.title)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                }
                
                Spacer()
                
                Image(systemName: "arrow.right.circle.fill")
                    .font(.title3)
                    .foregroundColor(.blue)
            }
            .padding(12)
            .background(Color.blue.opacity(0.1))
            .cornerRadius(12)
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
    }
    
    private var noResultsView: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 40))
                .foregroundStyle(.secondary.opacity(0.5))
            Text("Главы не найдены")
                .font(.headline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .listRowBackground(Color.clear)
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
                .foregroundStyle(.secondary)
            Text("Содержание отсутствует")
                .font(.headline)
                .foregroundColor(.secondary)
            Text("Эта книга не содержит глав")
                .font(.subheadline)
                .foregroundColor(.secondary.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
        .listRowBackground(Color.clear)
    }
}

struct ChapterRow: View {
    let chapter: Chapter
    let chapterNumber: Int
    let isCurrent: Bool
    let progress: Double
    let translationProgress: Double
    let onSelect: () -> Void
    
    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                // Chapter number badge
                Text("\(chapterNumber)")
                    .font(.caption.bold())
                    .foregroundColor(isCurrent ? .white : .secondary)
                    .frame(width: 28, height: 28)
                    .background(
                        Circle()
                            .fill(isCurrent ? Color.blue : Color.secondary.opacity(0.15))
                    )
                
                VStack(alignment: .leading, spacing: 6) {
                    Text(chapter.title)
                        .font(isCurrent ? .headline : .body)
                        .foregroundColor(.primary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    
                    if isCurrent && progress > 0 && progress < 1 {
                        HStack(spacing: 8) {
                            ProgressView(value: progress)
                                .tint(.blue)
                                .frame(maxWidth: 100)
                            
                            Text("\(Int(progress * 100))%")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    } else if progress >= 1 {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption)
                            Text("Прочитано")
                                .font(.caption)
                        }
                        .foregroundColor(.green)
                    }
                    
                    // Translation progress indicator
                    if translationProgress > 0 {
                        HStack(spacing: 6) {
                            Image(systemName: "globe")
                                .font(.caption2)
                            if translationProgress >= 1 {
                                Text("Переведено")
                                    .font(.caption2)
                            } else {
                                ProgressView(value: translationProgress)
                                    .tint(.purple)
                                    .frame(maxWidth: 60)
                                Text("\(Int(translationProgress * 100))%")
                                    .font(.caption2)
                            }
                        }
                        .foregroundColor(.purple.opacity(0.8))
                    }
                }
                
                Spacer()
                
                if isCurrent {
                    Text("Сейчас")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundColor(.blue)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.blue.opacity(0.1))
                        .clipShape(Capsule())
                }
            }
            .padding(.vertical, 6)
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
        onSelect: { _, _ in }
    )
}

#Preview("Empty") {
    ChaptersView(
        chapters: [],
        currentParagraphIndex: 0,
        totalParagraphs: 100,
        onSelect: { _, _ in }
    )
}
