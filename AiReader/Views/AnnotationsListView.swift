import SwiftUI
import SwiftData
import os

struct AnnotationsListView: View {
    let bookId: UUID
    let bookTitle: String
    let bookAuthor: String
    let chapters: [Chapter]
    let paragraphIndexMap: [UUID: Int]
    let theme: ReaderTheme
    var onNavigateToParagraph: ((UUID) -> Void)?
    var onDismiss: (() -> Void)?
    
    @Environment(\.modelContext) private var modelContext
    @State private var annotations: [SDAnnotation] = []
    @State private var searchText = ""
    @State private var selectedColor: AnnotationColor? = nil
    @State private var exportedFileURL: URL?
    @State private var showShareSheet = false
    
    var body: some View {
        NavigationStack {
            ZStack {
                // Premium background matching reader theme
                theme.backgroundColor.ignoresSafeArea()
                
                // Glass effect overlay
                LinearGradient(
                    colors: [theme.tintColor.opacity(0.05), .clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    if !annotations.isEmpty {
                        colorFilterBar
                            .padding(.vertical, 8)
                    }
                    
                    Group {
                        if annotations.isEmpty {
                            emptyState
                        } else if filteredAnnotations.isEmpty {
                            noResultsState
                        } else {
                            annotationsList
                        }
                    }
                }
            }
            .navigationTitle("Заметки")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Поиск в заметках...")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if !annotations.isEmpty {
                        Menu {
                            Button {
                                copyToClipboard()
                            } label: {
                                Label("Скопировать текст", systemImage: "doc.on.doc")
                            }
                            
                            Divider()
                            
                            Section("Экспорт файла") {
                                Button {
                                    exportMarkdown()
                                } label: {
                                    Label("Markdown", systemImage: "doc.text")
                                }
                                Button {
                                    exportPDF()
                                } label: {
                                    Label("PDF", systemImage: "doc.richtext")
                                }
                            }
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(theme.tintColor)
                        }
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { onDismiss?() }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(theme.secondaryTextColor)
                    }
                }
            }
            .onAppear { loadAnnotations() }
            .sheet(isPresented: $showShareSheet) {
                if let url = exportedFileURL {
                    ActivityViewControllerRepresentable(activityItems: [url])
                }
            }
            .background(Color.clear)
            .environment(\.colorScheme, theme.colorScheme)
        }
    }
    
    private var emptyState: some View {
        VStack(spacing: 24) {
            ZStack {
                Circle()
                    .fill(theme.tintColor.opacity(0.1))
                    .frame(width: 120, height: 120)
                
                Image(systemName: "highlighter")
                    .font(.system(size: 50))
                    .foregroundStyle(theme.tintColor)
            }
            
            VStack(spacing: 8) {
                Text("Нет заметок")
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundStyle(theme.textColor)
                
                Text("Выделите текст в книге и нажмите\n«Выделить» или «Заметка», чтобы добавить их сюда")
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(theme.secondaryTextColor)
                    .padding(.horizontal, 40)
            }
        }
    }
    
    private var annotationsList: some View {
        ScrollView {
            LazyVStack(spacing: 12, pinnedViews: [.sectionHeaders]) {
                ForEach(groupedAnnotations, id: \.chapter.id) { group in
                    Section {
                        ForEach(group.annotations, id: \.id) { annotation in
                            annotationRow(annotation)
                        }
                    } header: {
                        chapterHeader(group.chapter.title)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .scrollContentBackground(.hidden)
    }
    
    private func chapterHeader(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(.system(.caption, design: .rounded))
                .fontWeight(.bold)
                .textCase(.uppercase)
                .foregroundStyle(theme.secondaryTextColor)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background {
                    Capsule()
                        .fill(theme.backgroundColor)
                        .shadow(color: .black.opacity(0.05), radius: 5, y: 2)
                }
            Spacer()
        }
        .padding(.vertical, 8)
        .background(theme.backgroundColor)
    }
    
    private var colorFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                // "All" button
                Button {
                    withAnimation { selectedColor = nil }
                } label: {
                    Text("Все")
                        .font(.system(.caption, design: .rounded))
                        .fontWeight(.bold)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(selectedColor == nil ? theme.tintColor.opacity(0.15) : theme.textColor.opacity(0.05))
                        )
                        .foregroundStyle(selectedColor == nil ? theme.tintColor : theme.secondaryTextColor)
                }
                .buttonStyle(.plain)
                
                ForEach(AnnotationColor.allCases, id: \.self) { color in
                    Button {
                        withAnimation {
                            if selectedColor == color {
                                selectedColor = nil
                            } else {
                                selectedColor = color
                            }
                        }
                    } label: {
                        Circle()
                            .fill(color.color)
                            .frame(width: 24, height: 24)
                            .overlay {
                                if selectedColor == color {
                                    Circle()
                                        .stroke(theme.textColor, lineWidth: 2)
                                        .frame(width: 30, height: 30)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .frame(width: 32, height: 32)
                }
            }
            .padding(.horizontal)
        }
    }
    
    private var noResultsState: some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 40))
                .foregroundStyle(theme.secondaryTextColor.opacity(0.5))
            Text("Ничего не найдено")
                .font(.headline)
                .foregroundColor(theme.secondaryTextColor)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }
    
    // MARK: - Filter & Group Logic
    
    private var filteredAnnotations: [SDAnnotation] {
        annotations.filter { annotation in
            let matchesSearch = searchText.isEmpty || 
                annotation.text.localizedCaseInsensitiveContains(searchText) ||
                (annotation.note?.localizedCaseInsensitiveContains(searchText) ?? false)
            
            let matchesColor = selectedColor == nil || annotation.color == selectedColor
            
            return matchesSearch && matchesColor
        }
    }
    
    private struct AnnotationGroup {
        let chapter: Chapter
        var annotations: [SDAnnotation]
    }
    
    private var groupedAnnotations: [AnnotationGroup] {
        let filtered = filteredAnnotations
        guard !filtered.isEmpty else { return [] }
        
        var groups: [AnnotationGroup] = []
        
        // Find chapter for each annotation
        for annotation in filtered {
            guard let index = paragraphIndexMap[annotation.paragraphId] else { continue }
            
            // Find the best matching chapter
            let bestChapter = chapters.last { $0.startIndex <= index } ?? 
                chapters.first ?? Chapter(title: "Начало", startIndex: 0)
            
            if let groupIndex = groups.firstIndex(where: { $0.chapter.id == bestChapter.id }) {
                groups[groupIndex].annotations.append(annotation)
            } else {
                groups.append(AnnotationGroup(chapter: bestChapter, annotations: [annotation]))
            }
        }
        
        // Sort groups by chapter startIndex
        return groups.sorted { $0.chapter.startIndex < $1.chapter.startIndex }
    }
    
    private func annotationRow(_ annotation: SDAnnotation) -> some View {
        Button {
            Haptics.light()
            let paragraphId = annotation.paragraphId
            onDismiss?()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                onNavigateToParagraph?(paragraphId)
            }
        } label: {
            HStack(alignment: .top, spacing: 16) {
                // Color indicator
                RoundedRectangle(cornerRadius: 2)
                    .fill(annotation.color.color)
                    .frame(width: 4)
                    .padding(.vertical, 4)
                
                VStack(alignment: .leading, spacing: 10) {
                    if let note = annotation.note, !note.isEmpty {
                        // User's note (Primary)
                        Text(note)
                            .font(.body)
                            .fontWeight(.medium)
                            .foregroundStyle(theme.textColor)
                            .lineLimit(5)
                            .multilineTextAlignment(.leading)
                        
                        // Quoted book text (Secondary)
                        Text("\"\(annotation.text)\"")
                            .font(.system(.subheadline, design: .serif))
                            .italic()
                            .foregroundStyle(theme.secondaryTextColor)
                            .lineLimit(3)
                            .padding(.leading, 12)
                            .overlay(alignment: .leading) {
                                Rectangle()
                                    .fill(theme.secondaryTextColor.opacity(0.2))
                                    .frame(width: 2)
                                    .padding(.vertical, 2)
                            }
                    } else {
                        // Highlight only
                        Text(annotation.text)
                            .font(.system(.subheadline, design: .serif))
                            .foregroundStyle(theme.textColor)
                            .lineLimit(8)
                            .multilineTextAlignment(.leading)
                    }
                    
                    HStack {
                        Text(annotation.createdAt, format: .dateTime.day().month().year().hour().minute())
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(theme.secondaryTextColor.opacity(0.6))
                        
                        Spacer()
                        
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(theme.secondaryTextColor.opacity(0.4))
                    }
                }
            }
            .padding(16)
            .background {
                RoundedRectangle(cornerRadius: 20)
                    .fill(theme.textColor.opacity(0.04))
                    .overlay {
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(theme.textColor.opacity(0.06), lineWidth: 1)
                    }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) {
                deleteAnnotation(annotation)
            } label: {
                Label("Удалить", systemImage: "trash")
            }
        }
    }
    
    // MARK: - Data
    
    private func loadAnnotations() {
        let service = AnnotationService(modelContainer: modelContext.container)
        do {
            annotations = try service.fetchAnnotations(bookId: bookId)
        } catch {
            Log.error("Failed to fetch annotations: \(error.localizedDescription)", category: Log.database)
            annotations = []
        }
    }
    
    private func deleteAnnotation(_ annotation: SDAnnotation) {
        let service = AnnotationService(modelContainer: modelContext.container)
        do {
            try service.deleteAnnotation(id: annotation.id)
            annotations.removeAll { $0.id == annotation.id }
        } catch {
            Log.error("Failed to delete annotation: \(error.localizedDescription)", category: Log.database)
        }
    }
    
    // MARK: - Export
    
    private func copyToClipboard() {
        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .medium
        dateFormatter.timeStyle = .short
        dateFormatter.locale = Locale(identifier: "ru_RU")
        
        var text = "Заметки из книги «\(bookTitle)»\n\n"
        
        // Use grouped logic to match UI
        let groups = groupedAnnotations
        for group in groups {
            text += "--- \(group.chapter.title.uppercased()) ---\n\n"
            for ann in group.annotations {
                if let note = ann.note, !note.isEmpty {
                    text += "💡 \(note)\n"
                    text += "Цитата: «\(ann.text)»\n"
                } else {
                    text += "📌 \(ann.text)\n"
                }
                text += "(\(dateFormatter.string(from: ann.createdAt)))\n\n"
            }
        }
        
        UIPasteboard.general.string = text
        Haptics.success()
    }
    
    private func exportMarkdown() {
        let service = AnnotationsExportService()
        let url = service.exportMarkdown(
            bookTitle: bookTitle,
            bookAuthor: bookAuthor,
            annotations: filteredAnnotations,
            chapters: chapters,
            paragraphIndexMap: paragraphIndexMap
        )
        if let url = url {
            exportedFileURL = url
            showShareSheet = true
        }
    }
    
    private func exportPDF() {
        let service = AnnotationsExportService()
        let url = service.exportPDF(
            bookTitle: bookTitle,
            bookAuthor: bookAuthor,
            annotations: filteredAnnotations,
            chapters: chapters,
            paragraphIndexMap: paragraphIndexMap
        )
        if let url = url {
            exportedFileURL = url
            showShareSheet = true
        }
    }
}

// MARK: - Share Sheet

private struct ActivityViewControllerRepresentable: UIViewControllerRepresentable {
    let activityItems: [Any]
    
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
