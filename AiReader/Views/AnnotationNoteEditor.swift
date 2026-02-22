import SwiftUI
import SwiftData
import os

struct AnnotationNoteEditor: View {
    let selectedText: String
    let bookId: UUID
    let paragraphId: UUID
    let rangeLocation: Int
    let rangeLength: Int
    
    @State private var noteText: String = ""
    @State private var selectedColor: AnnotationColor = .yellow
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    
    /// If editing an existing annotation
    var existingAnnotation: SDAnnotation?
    var onSaved: (() -> Void)?
    var onDeleted: (() -> Void)?
    
    init(selectedText: String, bookId: UUID, paragraphId: UUID, rangeLocation: Int, rangeLength: Int, existingAnnotation: SDAnnotation? = nil, onSaved: (() -> Void)? = nil, onDeleted: (() -> Void)? = nil) {
        self.selectedText = selectedText
        self.bookId = bookId
        self.paragraphId = paragraphId
        self.rangeLocation = rangeLocation
        self.rangeLength = rangeLength
        self.existingAnnotation = existingAnnotation
        self.onSaved = onSaved
        self.onDeleted = onDeleted
        
        if let existing = existingAnnotation {
            _noteText = State(initialValue: existing.note ?? "")
            _selectedColor = State(initialValue: existing.color)
        }
    }
    
    var body: some View {
        NavigationStack {
            Form {
                // Preview of selected text
                Section("Выделенный текст") {
                    Text(selectedText)
                        .font(.system(.body, design: .serif))
                        .foregroundStyle(.secondary)
                        .lineLimit(5)
                }
                
                // Color picker
                Section("Цвет маркера") {
                    HStack(spacing: 16) {
                        ForEach(AnnotationColor.allCases, id: \.self) { color in
                            Circle()
                                .fill(color.color)
                                .frame(width: 36, height: 36)
                                .overlay(
                                    Circle()
                                        .stroke(Color.primary, lineWidth: selectedColor == color ? 3 : 0)
                                )
                                .overlay(
                                    Image(systemName: "checkmark")
                                        .font(.caption.bold())
                                        .foregroundColor(.primary)
                                        .opacity(selectedColor == color ? 1 : 0)
                                )
                                .onTapGesture {
                                    withAnimation(.spring(response: 0.3)) {
                                        selectedColor = color
                                    }
                                }
                        }
                    }
                    .padding(.vertical, 4)
                }
                
                // Note text
                Section("Заметка") {
                    TextEditor(text: $noteText)
                        .frame(minHeight: 100)
                        .font(.body)
                }
                
                // Delete button for existing annotations
                if existingAnnotation != nil {
                    Section {
                        Button(role: .destructive) {
                            deleteAnnotation()
                        } label: {
                            HStack {
                                Image(systemName: "trash")
                                Text("Удалить аннотацию")
                            }
                        }
                    }
                }
            }
            .navigationTitle(existingAnnotation != nil ? "Редактировать" : "Заметка")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        saveAnnotation()
                    }
                }
            }
        }
    }
    
    private func saveAnnotation() {
        let service = AnnotationService(modelContainer: modelContext.container)
        
        do {
            if let existing = existingAnnotation {
                try service.updateNote(id: existing.id, note: noteText)
                try service.updateColor(id: existing.id, color: selectedColor)
            } else {
                if noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    // Save as highlight only
                    try service.addHighlight(
                        bookId: bookId,
                        paragraphId: paragraphId,
                        text: selectedText,
                        color: selectedColor,
                        rangeLocation: rangeLocation,
                        rangeLength: rangeLength
                    )
                } else {
                    try service.addNote(
                        bookId: bookId,
                        paragraphId: paragraphId,
                        text: selectedText,
                        note: noteText,
                        color: selectedColor,
                        rangeLocation: rangeLocation,
                        rangeLength: rangeLength
                    )
                }
            }
            onSaved?()
            dismiss()
        } catch {
            Log.error("Failed to save annotation: \(error.localizedDescription)", category: Log.database)
            dismiss()
        }
    }
    
    private func deleteAnnotation() {
        guard let existing = existingAnnotation else { return }
        let service = AnnotationService(modelContainer: modelContext.container)
        
        do {
            try service.deleteAnnotation(id: existing.id)
            onDeleted?()
            dismiss()
        } catch {
            Log.error("Failed to delete annotation: \(error.localizedDescription)", category: Log.database)
            dismiss()
        }
    }
}
