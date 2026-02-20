import Foundation
import SwiftData
import os

@MainActor
class AnnotationService {
    private let modelContainer: ModelContainer
    
    init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
    }
    
    // MARK: - Fetch
    
    func fetchAnnotations(bookId: UUID) throws -> [SDAnnotation] {
        let context = modelContainer.mainContext
        let descriptor = FetchDescriptor<SDAnnotation>(
            predicate: #Predicate { $0.bookId == bookId },
            sortBy: [SortDescriptor(\.createdAt, order: .forward)]
        )
        return try context.fetch(descriptor)
    }
    
    func fetchAnnotations(bookId: UUID, paragraphId: UUID) throws -> [SDAnnotation] {
        let context = modelContainer.mainContext
        let descriptor = FetchDescriptor<SDAnnotation>(
            predicate: #Predicate { $0.bookId == bookId && $0.paragraphId == paragraphId },
            sortBy: [SortDescriptor(\.rangeLocation, order: .forward)]
        )
        return try context.fetch(descriptor)
    }
    
    // MARK: - Create
    
    @discardableResult
    func addHighlight(
        bookId: UUID,
        paragraphId: UUID,
        text: String,
        color: AnnotationColor = .yellow,
        rangeLocation: Int,
        rangeLength: Int
    ) throws -> SDAnnotation {
        let annotation = SDAnnotation(
            bookId: bookId,
            paragraphId: paragraphId,
            type: .highlight,
            text: text,
            color: color,
            rangeLocation: rangeLocation,
            rangeLength: rangeLength
        )
        modelContainer.mainContext.insert(annotation)
        try modelContainer.mainContext.save()
        return annotation
    }
    
    @discardableResult
    func addNote(
        bookId: UUID,
        paragraphId: UUID,
        text: String,
        note: String,
        color: AnnotationColor = .yellow,
        rangeLocation: Int,
        rangeLength: Int
    ) throws -> SDAnnotation {
        let annotation = SDAnnotation(
            bookId: bookId,
            paragraphId: paragraphId,
            type: .note,
            text: text,
            note: note,
            color: color,
            rangeLocation: rangeLocation,
            rangeLength: rangeLength
        )
        modelContainer.mainContext.insert(annotation)
        try modelContainer.mainContext.save()
        return annotation
    }
    
    // MARK: - Update
    
    func updateNote(id: UUID, note: String) throws {
        let context = modelContainer.mainContext
        let descriptor = FetchDescriptor<SDAnnotation>(predicate: #Predicate { $0.id == id })
        
        if let annotation = try context.fetch(descriptor).first {
            annotation.note = note.isEmpty ? nil : note
            annotation.typeRaw = note.isEmpty ? AnnotationType.highlight.rawValue : AnnotationType.note.rawValue
            try context.save()
        }
    }
    
    func updateColor(id: UUID, color: AnnotationColor) throws {
        let context = modelContainer.mainContext
        let descriptor = FetchDescriptor<SDAnnotation>(predicate: #Predicate { $0.id == id })
        
        if let annotation = try context.fetch(descriptor).first {
            annotation.colorRaw = color.rawValue
            try context.save()
        }
    }
    
    // MARK: - Delete
    
    func deleteAnnotation(id: UUID) throws {
        let context = modelContainer.mainContext
        try context.delete(model: SDAnnotation.self, where: #Predicate { $0.id == id })
        try context.save()
    }
    
    func deleteAllAnnotations(bookId: UUID) throws {
        let context = modelContainer.mainContext
        try context.delete(model: SDAnnotation.self, where: #Predicate { $0.bookId == bookId })
        try context.save()
    }
    
    // MARK: - Build Highlight Map for Rendering
    
    /// Groups annotations by paragraphId for efficient lookup during text rendering.
    func buildHighlightMap(for bookId: UUID) throws -> [UUID: [AnnotationHighlight]] {
        let annotations = try fetchAnnotations(bookId: bookId)
        var map: [UUID: [AnnotationHighlight]] = [:]
        
        for ann in annotations {
            let highlight = AnnotationHighlight(
                annotationId: ann.id,
                rangeLocation: ann.rangeLocation,
                rangeLength: ann.rangeLength,
                color: ann.color,
                hasNote: ann.note != nil && !(ann.note?.isEmpty ?? true)
            )
            map[ann.paragraphId, default: []].append(highlight)
        }
        
        return map
    }
}
