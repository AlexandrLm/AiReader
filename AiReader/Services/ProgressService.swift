import Foundation
import Combine

/// Service responsible for tracking and persisting reading progress.
@MainActor
final class ProgressService: ObservableObject {
    static let shared = ProgressService()
    
    private let databaseService: DatabaseService?
    private var saveTask: Task<Void, Never>?
    private var pendingSaves: [UUID: (position: Int, total: Int?)] = [:]
    
    private init() {
        self.databaseService = nil
    }
    
    init(databaseService: DatabaseService) {
        self.databaseService = databaseService
    }
    
    func saveProgress(for bookId: UUID, position: Int, total: Int? = nil) {
        pendingSaves[bookId] = (position, total)
        
        // Use debouncing to avoid excessive database writes
        saveTask?.cancel()
        saveTask = Task {
            do {
                try await Task.sleep(nanoseconds: UInt64(AppConfiguration.Performance.progressSaveDelay * 1_000_000_000))
                await performPendingSaves()
            } catch {
                // Task was cancelled
            }
        }
    }
    
    /// Immediately saves all pending progress updates.
    func forceSave() async {
        saveTask?.cancel()
        saveTask = nil
        await performPendingSaves()
    }
    
    func forceSaveSync() {
        saveTask?.cancel()
        saveTask = nil
        Task {
            await performPendingSaves()
        }
    }
    
    private func performPendingSaves() async {
        guard let db = databaseService else { return }
        
        let saves = pendingSaves
        pendingSaves.removeAll()
        
        for (bookId, (position, total)) in saves {
            do {
                try await db.updateProgress(bookId: bookId, position: position, total: total)
            } catch {
                print("ProgressService: Failed to save progress: \(error)")
                // Re-add to pending for retry on next attempt
                pendingSaves[bookId] = (position, total)
            }
        }
    }
}
