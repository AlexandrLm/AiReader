//
//  ChaptersView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import SwiftUI

struct ChaptersView: View {
    let chapters: [Chapter]
    let currentParagraphIndex: Int
    let totalParagraphs: Int
    let onSelect: (Int) -> Void
    
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            List {
                if chapters.isEmpty {
                    emptyStateView
                } else {
                    ForEach(chapters.indices, id: \.self) { idx in
                        let chapter = chapters[idx]
                        let nextChapterStart = idx + 1 < chapters.count
                            ? chapters[idx + 1].startIndex
                            : totalParagraphs
                        let isCurrent = isCurrentChapter(chapter, nextStart: nextChapterStart)
                        let progress = calculateProgress(chapter, nextStart: nextChapterStart)
                        
                        ChapterRow(
                            chapter: chapter,
                            isCurrent: isCurrent,
                            progress: progress,
                            onSelect: {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                onSelect(chapter.startIndex)
                                dismiss()
                            }
                        )
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Содержание")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }
    
    // MARK: - Helpers
    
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

// MARK: - Chapter Row Component

struct ChapterRow: View {
    let chapter: Chapter
    let isCurrent: Bool
    let progress: Double
    let onSelect: () -> Void
    
    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                // Current chapter indicator
                Circle()
                    .fill(isCurrent ? Color.blue : Color.clear)
                    .frame(width: 8, height: 8)
                    .animation(.easeInOut(duration: 0.2), value: isCurrent)
                
                VStack(alignment: .leading, spacing: 6) {
                    Text(chapter.title)
                        .font(isCurrent ? .headline : .body)
                        .foregroundColor(.primary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    
                    // Progress or status
                    if isCurrent && progress > 0 && progress < 1 {
                        // Current chapter with progress
                        ProgressView(value: progress)
                            .tint(.blue)
                            .scaleEffect(x: 1, y: 1.5, anchor: .center)
                    } else if progress >= 1 {
                        // Completed chapter
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption)
                            Text("Прочитано")
                                .font(.caption)
                        }
                        .foregroundColor(.green)
                    }
                }
                
                Spacer()
                
                // Chevron for current
                if isCurrent {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.blue)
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
        onSelect: { _ in }
    )
}

#Preview("Empty") {
    ChaptersView(
        chapters: [],
        currentParagraphIndex: 0,
        totalParagraphs: 100,
        onSelect: { _ in }
    )
}
