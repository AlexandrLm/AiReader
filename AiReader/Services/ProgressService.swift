//
//  ProgressService.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/11.
//

import Foundation
import Combine

/// Service responsible for tracking and persisting reading progress.
/// Extracted from BookManager for better separation of concerns.
@MainActor
final class ProgressService: ObservableObject {
    
    /// Shared instance
    static let shared = ProgressService()
    
    private let databaseService: DatabaseService?
    
    /// Debounce task for saving progress
    private var saveTask: Task<Void, Never>?
    
    /// Pending saves (bookId -> (position, total))
    private var pendingSaves: [UUID: (position: Int, total: Int?)] = [:]
    
    private init() {
        // Will be configured via configure() method
        self.databaseService = nil
    }
    
    /// Initialize with database service
    init(databaseService: DatabaseService) {
        self.databaseService = databaseService
    }
    
    // MARK: - Public API
    
    /// Saves reading progress with debouncing.
    /// Multiple calls within the debounce interval will be coalesced.
    /// - Parameters:
    ///   - bookId: The book's UUID
    ///   - position: Current paragraph index
    ///   - total: Total paragraphs (optional)
    func saveProgress(for bookId: UUID, position: Int, total: Int? = nil) {
        // Store pending save
        pendingSaves[bookId] = (position, total)
        
        // Cancel existing debounce task
        saveTask?.cancel()
        
        // Create new debounced save task
        saveTask = Task {
            do {
                try await Task.sleep(nanoseconds: UInt64(AppConfiguration.Performance.progressSaveDelay * 1_000_000_000))
                
                // Perform all pending saves
                await performPendingSaves()
            } catch {
                // Task was cancelled, saves will happen on next trigger or forceSave
            }
        }
    }
    
    /// Immediately saves all pending progress updates.
    /// Call this on app background or view disappear.
    func forceSave() async {
        saveTask?.cancel()
        saveTask = nil
        await performPendingSaves()
    }
    
    /// Synchronous force save for use in onDisappear
    func forceSaveSync() {
        saveTask?.cancel()
        saveTask = nil
        Task {
            await performPendingSaves()
        }
    }
    
    // MARK: - Private Helpers
    
    private func performPendingSaves() async {
        guard let db = databaseService else { return }
        
        let saves = pendingSaves
        pendingSaves.removeAll()
        
        for (bookId, (position, total)) in saves {
            do {
                try await db.updateProgress(bookId: bookId, position: position, total: total)
                print("ProgressService: Saved progress for \(bookId): \(position)")
            } catch {
                print("ProgressService: Failed to save progress: \(error)")
                // Re-add to pending for retry
                pendingSaves[bookId] = (position, total)
            }
        }
    }
}
