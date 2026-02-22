import Foundation
import SwiftUI
import Combine
import SwiftData
import os

@MainActor
class TranslationManager: ObservableObject {
    @Published var translations: [UUID: String] = [:] 
    @Published var isTranslating = false
    @Published var errorMessage: String?
    @Published var lastActiveParagraphIndex: Int = -1
    @Published var showAccessRequired: Bool = false
    
    /// Current display mode (persisted in UserDefaults)
    @Published var displayMode: TranslationDisplayMode = .replace {
        didSet {
            UserSettingsService.shared.translationDisplayModeRaw = displayMode.rawValue
            if displayMode != .off {
                preferredDisplayMode = displayMode
            }
        }
    }
    
    private var preferredDisplayMode: TranslationDisplayMode = .replace {
        didSet {
            UserSettingsService.shared.preferredTranslationDisplayModeRaw = preferredDisplayMode.rawValue
        }
    }
    
    /// Translation progress by chapter index (0.0 - 1.0)
    @Published var chapterTranslationProgress: [Int: Double] = [:]
    
    /// Target language for translations (e.g. "ru", "en", "de")
    @Published var targetLanguage: String = UserSettingsService.shared.targetLanguage {
        didSet {
            UserSettingsService.shared.targetLanguage = targetLanguage
        }
    }
    
    private let service = TranslationService()
    private var bookId: UUID?
    private var bookContent: BookContent?
    private var bookTitle: String = ""

    private var bookAuthor: String = ""
    @Published var bookGlossary: [String: String] = [:]
    
    private var modelContext: ModelContext?
    private var cancellables = Set<AnyCancellable>()
    private let translationTrigger = PassthroughSubject<Int, Never>()
    
    /// Tracks the start index of the currently in-flight translation batch to prevent duplicates
    private var pendingBatchStartIndex: Int? = nil
    
    private let maxBatchChars = 2500
    private let energyManager: any TranslationEnergyManaging

    init(energyManager: any TranslationEnergyManaging = TranslationEnergyManager.shared) {
        self.energyManager = energyManager
        // Restore display mode from UserDefaults
        if let mode = TranslationDisplayMode(rawValue: UserSettingsService.shared.translationDisplayModeRaw) {
            self.displayMode = mode
        }
        
        if let mode = TranslationDisplayMode(rawValue: UserSettingsService.shared.preferredTranslationDisplayModeRaw),
           mode != .off {
            self.preferredDisplayMode = mode
        }
        setupDebounce()
    }
    
    private func setupDebounce() {
        translationTrigger
            .debounce(for: .seconds(0.3), scheduler: RunLoop.main)
            .sink { [weak self] index in
                self?.performEnsureTranslation(for: index)
            }
            .store(in: &cancellables)
    }

    func configure(book: Book, content: BookContent, modelContext: ModelContext) {
        self.bookId = book.id
        self.bookTitle = book.title
        self.bookAuthor = book.author
        self.bookContent = content
        self.modelContext = modelContext
        
        loadFromDatabase(bookId: book.id)
        recalculateChapterProgress()
    }
    
    func ensureTranslation(for currentIndex: Int) {
        self.lastActiveParagraphIndex = currentIndex
        translationTrigger.send(currentIndex)
    }
    
    private func performEnsureTranslation(for currentIndex: Int) {
        guard currentIndex >= 0 else { return }
        guard let content = bookContent else { return }
        guard !isTranslating else { return }
        guard displayMode != .off else { return } // Stop if translation is disabled
        
        // Access Check: Pro users or Free users with energy
        let isPro = RevenueCatSubscriptionManager.shared.isPro
        let hasEnergy = energyManager.canTranslate(charCount: 100) // estimate
        
        if !isPro && !hasEnergy {
            // Free user out of energy - handled by ReaderView overlay
            return
        }
        
        let lastTranslatedIndex = getLastTranslatedIndex()
        let bufferThreshold = 100
        
        // Use lastActiveParagraphIndex (actual user position) instead of currentIndex (prefetch cursor)
        if lastTranslatedIndex > self.lastActiveParagraphIndex + bufferThreshold {
            return
        }
        
        if isBatchTranslated(from: currentIndex, count: 10) {
            if lastTranslatedIndex >= content.paragraphs.count - bufferThreshold {
                return
            }
        }
        
        let startIdx = findFirstUntranslatedIndex(startingFrom: max(0, currentIndex - 3))
        guard startIdx != -1 else { return }
        
        // DUPLICATE FIX: Skip if we're already translating this batch
        if let pendingStart = pendingBatchStartIndex {
            // If the new request is for nearby paragraphs (within batch size), skip it
            if abs(startIdx - pendingStart) < 25 {
                #if DEBUG
                Log.info("[Translation] Skipping duplicate request: pending=\(pendingStart), new=\(startIdx)", category: Log.translation)
                #endif
                return
            }
        }
        
        var segments: [Paragraph] = []
        var totalChars = 0
        
        for i in startIdx..<content.paragraphs.count {
            let para = content.paragraphs[i]
            let paraLength = para.content.count
            
            guard !para.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            
            if totalChars + paraLength > maxBatchChars && !segments.isEmpty {
                break
            }
            
            segments.append(para)
            totalChars += paraLength
            
            if segments.count >= 20 {
                break
            }
        }
        
        guard !segments.isEmpty else { return }
        
        let endIdx = startIdx + segments.count
        let context = getContext(before: startIdx, content: content)
        
        isTranslating = true
        pendingBatchStartIndex = startIdx  // Track pending batch
        errorMessage = nil
        
        // CRITICAL FIX: Capture bookId before async Task to prevent saving to wrong book
        let capturedBookId = self.bookId
        
        Task {
            do {
                // Prepare glossary for this batch
                let batchText = segments.map { $0.content }.joined(separator: " ")
                let batchGlossary = self.filterGlossary(text: batchText)
                
                let translatedSegments = try await service.translateBatch(
                    segments: segments.map { TranslationSegment(id: $0.id.uuidString, text: $0.content) },
                    context: context,
                    targetLanguage: self.targetLanguage,
                    glossary: batchGlossary
                )
                
                await MainActor.run { [weak self] in
                    guard let self = self else { return }
                    
                    // CRITICAL: Verify book hasn't changed during translation
                    guard self.bookId == capturedBookId else {
                        self.isTranslating = false
                        return
                    }
                    
                    if translatedSegments.isEmpty {
                         self.isTranslating = false
                         return
                    }
                    
                    var translationsToSave: [(UUID, String)] = []
                    var totalCharsTranslated = 0
                    for segment in translatedSegments {
                        if let uuid = UUID(uuidString: segment.id) {
                            self.translations[uuid] = segment.text
                            translationsToSave.append((uuid, segment.text))
                            totalCharsTranslated += segment.text.count
                        }
                    }
                    
                    // CRITICAL FIX: Consume energy after successful translation
                    if !RevenueCatSubscriptionManager.shared.isPro {
                        _ = self.energyManager.consumeEnergy(charCount: totalCharsTranslated)
                        
                        #if DEBUG
                        Log.info("[Energy] Consumed for \(totalCharsTranslated) chars, remaining: \(self.energyManager.currentEnergy)", category: Log.translation)
                        #endif
                    }
                    
                    self.saveBatchToDatabase(translations: translationsToSave)
                    self.recalculateChapterProgress()
                    self.isTranslating = false
                    self.pendingBatchStartIndex = nil  // Clear pending batch tracker
                    
                    if endIdx < content.paragraphs.count {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                            self?.performEnsureTranslation(for: endIdx - 5)
                        }
                    }
                }
                
            } catch {
                Log.error("Batch translation failed: \(error.localizedDescription)", category: Log.translation)
                await MainActor.run { [weak self] in
                    // Note: unauthorized errors for free users are now handled by energy overlay
                    self?.errorMessage = error.localizedDescription
                    self?.isTranslating = false
                    self?.pendingBatchStartIndex = nil  // Clear pending batch tracker
                }
            }
        }
    }
    
    private func isBatchTranslated(from index: Int, count: Int) -> Bool {
        guard let content = bookContent else { return false }
        let endIndex = min(index + count, content.paragraphs.count)
        
        for i in index..<endIndex {
            if translations[content.paragraphs[i].id] == nil {
                return false
            }
        }
        return true
    }
    
    private func getLastTranslatedIndex() -> Int {
        guard let content = bookContent else { return -1 }
        
        var lastIdx = -1
        for (idx, para) in content.paragraphs.enumerated() {
            if para.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if lastIdx == idx - 1 || lastIdx == -1 {
                    lastIdx = idx
                }
                continue
            }
            
            if translations[para.id] != nil {
                lastIdx = idx
            } else {
                break
            }
        }
        return lastIdx
    }
    
    private func findFirstUntranslatedIndex(startingFrom index: Int) -> Int {
        guard let content = bookContent else { return -1 }
        guard index < content.paragraphs.count else { return -1 }
        
        for i in index..<content.paragraphs.count {
            if content.paragraphs[i].content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                continue
            }
            
            if translations[content.paragraphs[i].id] == nil {
                return i
            }
        }
        return -1
    }
    
    private func getContext(before index: Int, content: BookContent) -> String {
        var contextString = ""
        
        let windowSize = 5
        let contextStart = max(0, index - windowSize)
        let contextEnd = index
        
        if contextStart < contextEnd {
            contextString = content.paragraphs[contextStart..<contextEnd]
                .map { $0.content }
                .joined(separator: "\n\n")
        }
        
        return contextString
    }
    
    func loadFromDatabase(bookId: UUID) {
        guard let context = modelContext else { return }
        
        let descriptor = FetchDescriptor<Translation>(
            predicate: #Predicate { $0.bookId == bookId }
        )
        
        do {
            let loadedTranslations = try context.fetch(descriptor)
            self.translations = Dictionary(loadedTranslations.map { ($0.paragraphId, $0.text) }, uniquingKeysWith: { (_, last) in last })
        } catch {
            Log.error("Failed to load translations from DB: \(error)", category: Log.database)
        }
        
        loadGlossary(bookId: bookId)
    }
    
    func loadGlossary(bookId: UUID) {
        guard let context = modelContext else { return }
        
        let glossaryDescriptor = FetchDescriptor<GlossaryItem>(
            predicate: #Predicate { $0.bookId == bookId }
        )
        do {
            let items = try context.fetch(glossaryDescriptor)
            self.bookGlossary = Dictionary(items.map { ($0.term, $0.translation) }, uniquingKeysWith: { (_, last) in last })
        } catch {
            Log.error("Failed to load glossary: \(error)", category: Log.database)
        }
    }
    
    private func saveBatchToDatabase(translations: [(UUID, String)]) {
        guard let context = modelContext, let bookId = bookId else { return }
        guard !translations.isEmpty else { return }
        
        let paragraphIds = translations.map { $0.0 }
        
        let descriptor = FetchDescriptor<Translation>(
            predicate: #Predicate { $0.bookId == bookId }
        )
        
        var existingMap: [UUID: Translation] = [:]
        do {
            let existingTranslations = try context.fetch(descriptor)
            for t in existingTranslations where paragraphIds.contains(t.paragraphId) {
                existingMap[t.paragraphId] = t
            }
        } catch {
            Log.error("Failed to fetch existing translations for update: \(error.localizedDescription)", category: Log.database)
        }
        
        for (paragraphId, text) in translations {
            if let existing = existingMap[paragraphId] {
                existing.text = text
            } else {
                let newTranslation = Translation(bookId: bookId, paragraphId: paragraphId, text: text)
                context.insert(newTranslation)
            }
        }
        
        do {
            try context.save()
        } catch {
            Log.error("Batch DB Save Error: \(error)", category: Log.database)
        }
    }
    
    func clearTranslations() {
        guard let context = modelContext, let bookId = bookId else { return }
        
        translations.removeAll()
        chapterTranslationProgress.removeAll()
        isTranslating = false
        errorMessage = nil
        
        do {
            try context.delete(model: Translation.self, where: #Predicate { $0.bookId == bookId })
            try context.save()
        } catch {
            Log.error("Failed to clear translations from DB: \(error)", category: Log.database)
        }
    }
    
    // MARK: - Chapter Progress Calculation
    
    /// Recalculates translation progress for each chapter
    func recalculateChapterProgress() {
        guard let content = bookContent, !content.chapters.isEmpty else {
            chapterTranslationProgress = [:]
            return
        }
        
        // Capture data needed for background calculation to avoid MainActor isolation issues
        let paragraphs = content.paragraphs
        let chapters = content.chapters
        let currentTranslations = self.translations
        
        Task.detached(priority: .userInitiated) {
            var progress: [Int: Double] = [:]
            
            for (chapterIndex, chapter) in chapters.enumerated() {
                let startIdx = chapter.startIndex
                let endIdx = chapterIndex + 1 < chapters.count 
                    ? chapters[chapterIndex + 1].startIndex 
                    : paragraphs.count
                
                guard startIdx < endIdx else {
                    progress[chapterIndex] = 0
                    continue
                }
                
                var translated = 0
                var total = 0
                
                for i in startIdx..<endIdx {
                    let para = paragraphs[i]
                    // Skip empty paragraphs
                    if para.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        continue
                    }
                    total += 1
                    if currentTranslations[para.id] != nil {
                        translated += 1
                    }
                }
                
                progress[chapterIndex] = total > 0 ? Double(translated) / Double(total) : 0
            }
            
            let finalProgress = progress
            await MainActor.run { [weak self] in
                self?.chapterTranslationProgress = finalProgress
            }
        }
    }
    
    // MARK: - Selection Translation
    
    /// Translate a specific text selection (doesn't use cached translation)
    func translateSelection(text: String, paragraphId: UUID? = nil) async throws -> String {
        // Access Check: Pro users or Free users with energy
        let isPro = RevenueCatSubscriptionManager.shared.isPro
        let hasEnergy = energyManager.canTranslate(charCount: text.count)
        
        if !isPro && !hasEnergy {
            // Free user out of energy
            throw TranslationError.unauthorized
        }
        
        // Create a temporary segment for translation
        let segmentId = paragraphId?.uuidString ?? UUID().uuidString
        let segment = TranslationSegment(id: segmentId, text: text)
        
        let context = ""
        
        let batchGlossary = self.filterGlossary(text: text)
        
        let result = try await service.translateBatch(
            segments: [segment],
            context: context,
            targetLanguage: targetLanguage,
            glossary: batchGlossary
        )
        
        guard let translated = result.first else {
            throw TranslationError.noData
        }
        
        // Optionally save to database if paragraphId provided
        if let paraId = paragraphId, let _ = bookId {
            translations[paraId] = translated.text
            saveBatchToDatabase(translations: [(paraId, translated.text)])
            recalculateChapterProgress()
        }
        
        return translated.text
    }
    
    func toggleTranslation() {
        if displayMode == .off {
            displayMode = preferredDisplayMode
        } else {
            displayMode = .off
        }
    }

    
    func addGlossaryTerm(term: String, translation: String) {
        guard let bookId = self.bookId, let context = self.modelContext else { return }
        
        // Update memory immediately
        bookGlossary[term] = translation
        
        // Update Database
        let descriptor = FetchDescriptor<GlossaryItem>(
            predicate: #Predicate { $0.bookId == bookId && $0.term == term }
        )
        
        do {
            if let existing = try context.fetch(descriptor).first {
                existing.translation = translation
            } else {
                let newItem = GlossaryItem(bookId: bookId, term: term, translation: translation)
                context.insert(newItem)
            }
            try context.save()
        } catch {
            Log.error("Failed to save glossary term: \(error)", category: Log.database)
        }
    }
    
    func removeGlossaryTerm(term: String) {
        guard let bookId = self.bookId, let context = self.modelContext else { return }
        
        bookGlossary.removeValue(forKey: term)
        
        let descriptor = FetchDescriptor<GlossaryItem>(
            predicate: #Predicate { $0.bookId == bookId && $0.term == term }
        )
        
        do {
            if let existing = try context.fetch(descriptor).first {
                context.delete(existing)
                try context.save()
            }
        } catch {
            Log.error("Failed to delete glossary term: \(error)", category: Log.database)
        }
    }
    
    private func filterGlossary(text: String) -> [String: String]? {
        guard !bookGlossary.isEmpty else { return nil }
        
        var relevant: [String: String] = [:]
        let lowerText = text.lowercased()
        
        for (term, translation) in bookGlossary {
            // Compromise Logic: Case-insensitive regex with word boundary check
            // Pattern: \bTerm\w*
            // Matches: "Term", "terms", "Term's"
            // Does NOT match: "Determine" (no start boundary), "Terminal" (matches, which is usually desired for simple roots)
            
            let pattern = "\\b\(NSRegularExpression.escapedPattern(for: term))\\w*"
            
            do {
                let regex = try NSRegularExpression(pattern: pattern, options: .caseInsensitive)
                let range = NSRange(location: 0, length: text.utf16.count)
                if regex.firstMatch(in: text, options: [], range: range) != nil {
                     relevant[term] = translation
                }
            } catch {
                Log.error("Invalid regex pattern for term '\(term)': \(error.localizedDescription)", category: Log.translation)
                // Fallback to simple contains if regex fails
                 if lowerText.contains(term.lowercased()) {
                    relevant[term] = translation
                }
            }
        }
        return relevant.isEmpty ? nil : relevant
    }
}
