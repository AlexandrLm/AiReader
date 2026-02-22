import SwiftUI
import SwiftData

struct AnnotationsListView: View {
    let bookId: UUID
    let bookTitle: String
    let bookAuthor: String
    let chapters: [Chapter]
    let theme: ReaderTheme
    var onNavigateToParagraph: ((UUID) -> Void)?
    var onDismiss: (() -> Void)?
    
    @Environment(\.modelContext) private var modelContext
    @State private var annotations: [SDAnnotation] = []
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
                
                Group {
                    if annotations.isEmpty {
                        emptyState
                    } else {
                        annotationsList
                    }
                }
            }
            .navigationTitle("Заметки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(action: { onDismiss?() }) {
                        Text("Закрыть")
                            .foregroundStyle(theme.tintColor)
                    }
                }
                if !annotations.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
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
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                                .foregroundStyle(theme.tintColor)
                        }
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
            LazyVStack(spacing: 12) {
                ForEach(annotations, id: \.id) { annotation in
                    annotationRow(annotation)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .scrollContentBackground(.hidden)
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
                // Color bar
                RoundedRectangle(cornerRadius: 2)
                    .fill(annotation.color.color)
                    .frame(width: 4)
                    .padding(.vertical, 4)
                
                VStack(alignment: .leading, spacing: 8) {
                    // Highlighted text
                    Text(annotation.text)
                        .font(.system(.subheadline, design: .serif))
                        .foregroundStyle(theme.textColor)
                        .lineLimit(4)
                        .multilineTextAlignment(.leading)
                    
                    // Note text
                    if let note = annotation.note, !note.isEmpty {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "note.text")
                                .font(.caption2)
                                .foregroundStyle(theme.secondaryTextColor)
                            Text(note)
                                .font(.caption)
                                .foregroundStyle(theme.secondaryTextColor)
                                .lineLimit(3)
                        }
                        .padding(.top, 2)
                    }
                    
                    // Date
                    Text(annotation.createdAt, format: .dateTime.day().month().year())
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.secondaryTextColor.opacity(0.6))
                        .padding(.top, 4)
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(theme.secondaryTextColor.opacity(0.4))
                    .padding(.top, 4)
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
            annotations = []
        }
    }
    
    private func deleteAnnotation(_ annotation: SDAnnotation) {
        let service = AnnotationService(modelContainer: modelContext.container)
        do {
            try service.deleteAnnotation(id: annotation.id)
            annotations.removeAll { $0.id == annotation.id }
        } catch {
            // Silently fail
        }
    }
    
    // MARK: - Export
    
    private func exportMarkdown() {
        let service = AnnotationsExportService()
        let url = service.exportMarkdown(
            bookTitle: bookTitle,
            bookAuthor: bookAuthor,
            annotations: annotations,
            chapters: chapters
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
            annotations: annotations,
            chapters: chapters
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
