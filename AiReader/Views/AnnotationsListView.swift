import SwiftUI
import SwiftData

struct AnnotationsListView: View {
    let bookId: UUID
    let bookTitle: String
    let bookAuthor: String
    let chapters: [Chapter]
    let theme: ReaderTheme
    var onNavigateToParagraph: ((Int) -> Void)?
    var onDismiss: (() -> Void)?
    
    @Environment(\.modelContext) private var modelContext
    @State private var annotations: [SDAnnotation] = []
    @State private var showExportOptions = false
    @State private var exportedFileURL: URL?
    @State private var showShareSheet = false
    
    var body: some View {
        NavigationStack {
            Group {
                if annotations.isEmpty {
                    emptyState
                } else {
                    annotationsList
                }
            }
            .navigationTitle("Заметки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { onDismiss?() }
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
        }
    }
    
    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "highlighter")
                .font(.system(size: 50))
                .foregroundColor(.secondary)
            Text("Нет заметок")
                .font(.title3)
                .foregroundColor(.secondary)
            Text("Выделите текст в книге и нажмите\n«Выделить» или «Заметка»")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
    }
    
    private var annotationsList: some View {
        List {
            ForEach(annotations, id: \.id) { annotation in
                annotationRow(annotation)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            deleteAnnotation(annotation)
                        } label: {
                            Label("Удалить", systemImage: "trash")
                        }
                    }
            }
        }
        .listStyle(.insetGrouped)
    }
    
    private func annotationRow(_ annotation: SDAnnotation) -> some View {
        Button {
            onDismiss?()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                // Find paragraph index via paragraphId — we pass -1 as fallback
                // The caller will resolve paragraphId to index
                onNavigateToParagraph?(-1) // Will be resolved by ReaderView
            }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                // Color bar
                RoundedRectangle(cornerRadius: 2)
                    .fill(annotation.color.color)
                    .frame(width: 4)
                
                VStack(alignment: .leading, spacing: 6) {
                    // Highlighted text
                    Text(annotation.text)
                        .font(.system(.subheadline, design: .serif))
                        .foregroundColor(.primary)
                        .lineLimit(3)
                    
                    // Note text
                    if let note = annotation.note, !note.isEmpty {
                        HStack(alignment: .top, spacing: 4) {
                            Image(systemName: "note.text")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            Text(note)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(2)
                        }
                    }
                    
                    // Date
                    Text(annotation.createdAt, format: .dateTime.day().month().year())
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                
                Spacer()
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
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
