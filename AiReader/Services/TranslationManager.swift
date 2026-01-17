import Foundation
import SwiftUI
import Combine
import SwiftData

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
            UserDefaults.standard.set(displayMode.rawValue, forKey: "translationDisplayMode")
            if displayMode != .off {
                preferredDisplayMode = displayMode
            }
        }
    }
    
    private var preferredDisplayMode: TranslationDisplayMode = .replace {
        didSet {
            UserDefaults.standard.set(preferredDisplayMode.rawValue, forKey: "preferredTranslationDisplayMode")
        }
    }
    
    /// Translation progress by chapter index (0.0 - 1.0)
    @Published var chapterTranslationProgress: [Int: Double] = [:]
    
    /// Target language for translations (e.g. "ru", "en", "de")
    @Published var targetLanguage: String = UserDefaults.standard.string(forKey: "targetTranslationLanguage") ?? AppConfiguration.API.defaultTargetLanguage {
        didSet {
            UserDefaults.standard.set(targetLanguage, forKey: "targetTranslationLanguage")
        }
    }
    
    private let service = TranslationService()
    private var bookId: UUID?
    private var bookContent: BookContent?
    private var bookTitle: String = ""
    private var bookAuthor: String = ""
    
    private var modelContext: ModelContext?
    private var cancellables = Set<AnyCancellable>()
    private let translationTrigger = PassthroughSubject<Int, Never>()
    
    private let maxBatchChars = 2500

    init() {
        // Restore display mode from UserDefaults
        if let savedMode = UserDefaults.standard.string(forKey: "translationDisplayMode"),
           let mode = TranslationDisplayMode(rawValue: savedMode) {
            self.displayMode = mode
        }
        
        if let savedPreferred = UserDefaults.standard.string(forKey: "preferredTranslationDisplayMode"),
           let mode = TranslationDisplayMode(rawValue: savedPreferred),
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
        
        // License Check
        guard LicenseService.shared.isPro else {
            // Only trigger paywall if we actually need to translate something
            // Check if we already have translations for this range to avoid annoyance?
            // For now, strict gate: if they activate translation mode, they need a key.
            // But this method is called often. We should only show paywall once or if explicitly requested?
            // translationTrigger comes from "ensureTranslation".
            // If the user turned on "AI Translation", they expect it.
            
            // To avoid spamming the paywall on every scroll, we might check if we've shown it recently
            // Or only show it if the user explicitly toggled the mode.
            // But here we are deep in the logic.
            // Let's sets showAccessRequired = true, the View will handle presentation (and dedup).
            showAccessRequired = true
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
        errorMessage = nil
        
        // CRITICAL FIX: Capture bookId before async Task to prevent saving to wrong book
        let capturedBookId = self.bookId
        
        Task {
            do {
                // Use License Key if available
                let activeKey = LicenseService.shared.licenseKey ?? ""
                let deviceId = LicenseService.shared.deviceId
                
                guard !activeKey.isEmpty else {
                    await MainActor.run { self.showAccessRequired = true }
                    return 
                }
                
                let translatedSegments = try await service.translateBatch(
                    segments: segments.map { TranslationSegment(id: $0.id.uuidString, text: $0.content) },
                    context: context,
                    licenseKey: activeKey,
                    deviceId: deviceId,
                    targetLanguage: self.targetLanguage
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
                    for segment in translatedSegments {
                        if let uuid = UUID(uuidString: segment.id) {
                            self.translations[uuid] = segment.text
                            translationsToSave.append((uuid, segment.text))
                        }
                    }
                    
                    self.saveBatchToDatabase(translations: translationsToSave)
                    self.recalculateChapterProgress()
                    self.isTranslating = false
                    
                    if endIdx < content.paragraphs.count {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                            self?.performEnsureTranslation(for: endIdx - 5)
                        }
                    }
                }
                
            } catch {
                await MainActor.run { [weak self] in
                    if let transError = error as? TranslationError, case .unauthorized = transError {
                        self?.showAccessRequired = true
                    }
                    self?.errorMessage = error.localizedDescription
                    self?.isTranslating = false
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
        // Engineering Wisdom:
        // 1. Metadata Injection (Title/Author)
        // 2. Global Style Instructions
        // 3. Sliding Window / Overlapping (Previous 5 paragraphs as context)
        
        var contextString = """
        Context: You are translating the book '\(bookTitle)' by \(bookAuthor).
        Target audience: Russian readers.
        Style: Maintain a literary, slightly archaic style suitable for the genre.
        
        Previous text (for context only):
        """
        
        let windowSize = 5
        let contextStart = max(0, index - windowSize)
        let contextEnd = index
        
        if contextStart < contextEnd {
            let previousText = content.paragraphs[contextStart..<contextEnd]
                .map { $0.content }
                .joined(separator: "\n\n")
            
            contextString += "\n" + previousText
        } else {
            contextString += "\n(Beginning of book)"
        }
        
        return contextString
    }
    
    private func loadFromDatabase(bookId: UUID) {
        guard let context = modelContext else { return }
        
        let descriptor = FetchDescriptor<Translation>(
            predicate: #Predicate { $0.bookId == bookId }
        )
        
        do {
            let loadedTranslations = try context.fetch(descriptor)
            self.translations = Dictionary(loadedTranslations.map { ($0.paragraphId, $0.text) }, uniquingKeysWith: { (_, last) in last })
        } catch {
            print("Failed to load translations from DB: \(error)")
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
        if let existingTranslations = try? context.fetch(descriptor) {
            for t in existingTranslations where paragraphIds.contains(t.paragraphId) {
                existingMap[t.paragraphId] = t
            }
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
            print("TranslationManager: Batch DB Save Error: \(error)")
        }
    }
    
    func reset() {
        translations.removeAll()
        chapterTranslationProgress.removeAll()
        isTranslating = false
        errorMessage = nil
        lastActiveParagraphIndex = -1
        bookContent = nil
        bookId = nil

        modelContext = nil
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
            print("Failed to clear translations from DB: \(error)")
        }
    }
    
    // MARK: - Chapter Progress Calculation
    
    /// Recalculates translation progress for each chapter
    func recalculateChapterProgress() {
        guard let content = bookContent, !content.chapters.isEmpty else {
            chapterTranslationProgress = [:]
            return
        }
        
        var progress: [Int: Double] = [:]
        let paragraphs = content.paragraphs
        let chapters = content.chapters
        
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
                if translations[para.id] != nil {
                    translated += 1
                }
            }
            
            progress[chapterIndex] = total > 0 ? Double(translated) / Double(total) : 0
        }
        
        chapterTranslationProgress = progress
    }
    
    // MARK: - Selection Translation
    
    /// Translate a specific text selection (doesn't use cached translation)
    func translateSelection(text: String, paragraphId: UUID? = nil) async throws -> String {
        guard LicenseService.shared.isPro else {
            showAccessRequired = true
            throw TranslationError.unauthorized
        }
        
        let activeKey = LicenseService.shared.licenseKey ?? ""
        let deviceId = LicenseService.shared.deviceId
        
        guard !activeKey.isEmpty else {
            showAccessRequired = true
            throw TranslationError.unauthorized
        }
        
        // Create a temporary segment for translation
        let segmentId = paragraphId?.uuidString ?? UUID().uuidString
        let segment = TranslationSegment(id: segmentId, text: text)
        
        let context = """
        Context: Quick translation of selected text from '\(bookTitle)' by \(bookAuthor).
        Translate naturally, preserving meaning and style.
        """
        
        let result = try await service.translateBatch(
            segments: [segment],
            context: context,
            licenseKey: activeKey,
            deviceId: deviceId,
            targetLanguage: targetLanguage
        )
        
        guard let translated = result.first else {
            throw TranslationError.noData
        }
        
        // Optionally save to database if paragraphId provided
        if let paraId = paragraphId, let bookId = bookId {
            translations[paraId] = translated.text
            saveBatchToDatabase(translations: [(paraId, translated.text)])
            recalculateChapterProgress()
        }
        
        return translated.text
    }
    
    /// Cycle through display modes: off -> replace -> parallel -> off
    func toggleTranslation() {
        if displayMode == .off {
            displayMode = preferredDisplayMode
        } else {
            displayMode = .off
        }
    }
    
    func cycleDisplayMode() {
        // Deprecated: Use toggleTranslation() for 2-state toggle
        // Or keep for settings? Settings sets mode directly.
        displayMode = displayMode.next
    }
}
