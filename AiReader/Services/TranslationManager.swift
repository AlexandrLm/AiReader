//
//  TranslationManager.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/03.
//

import Foundation
import SwiftUI
import Combine
import SwiftData

@MainActor
class TranslationManager: ObservableObject {
    @Published var translations: [UUID: String] = [:] // Кэш в памяти для быстрого доступа UI
    @Published var isTranslating = false
    @Published var errorMessage: String?
    @Published var lastActiveParagraphIndex: Int = -1
    
    private let service = TranslationService()
    private var bookId: UUID?
    private var bookContent: BookContent?
    private var apiKey: String = ""
    private var modelId: String = "xiaomi/mimo-v2-flash:free"
    
    // SwiftData Context
    private var modelContext: ModelContext?
    
    // ОПТИМИЗАЦИЯ: Дебаунсинг и префетчинг
    private var cancellables = Set<AnyCancellable>()
    private let translationTrigger = PassthroughSubject<Int, Never>()
    
    // Размер пачки в символах для перевода
    private let maxBatchChars = 2500

    init() {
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

    // Инициализация с данными книги и контекстом БД
    func configure(bookId: UUID, content: BookContent, apiKey: String, modelId: String = "xiaomi/mimo-v2-flash:free", modelContext: ModelContext) {
        self.bookId = bookId
        self.bookContent = content
        self.apiKey = apiKey
        self.modelId = modelId
        self.modelContext = modelContext
        
        loadFromDatabase(bookId: bookId)
    }
    
    // Основная функция: Проверка и запуск перевода для позиции (публичная, с дебаунсом)
    func ensureTranslation(for currentIndex: Int) {
        print("TranslationManager: ensureTranslation called for index: \(currentIndex)")
        // Отправляем в стрим для дебаунса
        translationTrigger.send(currentIndex)
    }
    
    // Внутренняя реализация
    private func performEnsureTranslation(for currentIndex: Int) {
        guard currentIndex >= 0 else { return }
        guard !apiKey.isEmpty, let content = bookContent else { return }
        guard !isTranslating else { return }
        
        // Удаляем проверку времени, так как используем debounce

        
        print("TranslationManager: performEnsureTranslation executing for index: \(currentIndex)")
        
        self.lastActiveParagraphIndex = currentIndex
        
        let lastTranslatedIndex = getLastTranslatedIndex()
        print("TranslationManager: Last translated index: \(lastTranslatedIndex)")
        let bufferThreshold = 40
        
        if lastTranslatedIndex > currentIndex + bufferThreshold {
            print("TranslationManager: Buffer sufficient. Skipping.")
            return
        }
        
        if isBatchTranslated(from: currentIndex, count: 10) {
            print("TranslationManager: Current batch already translated.")
            if lastTranslatedIndex < content.paragraphs.count - bufferThreshold {
                // Продолжаем переводе в фоне
                print("TranslationManager: Continuing background translation.")
            } else {
                print("TranslationManager: All near content translated.")
                return
            }
        }
        
        let startIdx = findFirstUntranslatedIndex(startingFrom: max(0, currentIndex - 3))
        print("TranslationManager: First untranslated index: \(startIdx)")
        guard startIdx != -1 else { return }
        
        // Сбор сегментов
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
                let translatedSegments = try await service.translateBatch(
                    segments: segments.map { TranslationSegment(id: $0.id.uuidString, text: $0.content) },
                    context: context,
                    apiKey: apiKey,
                    modelId: modelId
                )
                
                print("TranslationManager: API response received. Segments: \(translatedSegments.count)")
                
                await MainActor.run { [weak self] in
                    guard let self = self else { return }
                    
                    // CRITICAL: Verify book hasn't changed during translation
                    guard self.bookId == capturedBookId else {
                        print("⚠️ TranslationManager: Book changed during translation. Discarding \(translatedSegments.count) translations for old book")
                        self.isTranslating = false
                        return
                    }
                    
                    if translatedSegments.isEmpty {
                         print("TranslationManager: Empty translation response")
                         self.isTranslating = false
                         return
                    }
                    
                    print("TranslationManager: Saving translations to cache and DB")
                    
                    // ОПТИМИЗАЦИЯ: Сначала обновляем кэш в памяти, потом делаем ОДИН batch save в БД
                    var translationsToSave: [(UUID, String)] = []
                    for segment in translatedSegments {
                        if let uuid = UUID(uuidString: segment.id) {
                            self.translations[uuid] = segment.text
                            translationsToSave.append((uuid, segment.text))
                        }
                    }
                    
                    // Пакетное сохранение — один раз!
                    self.saveBatchToDatabase(translations: translationsToSave)
                    
                    print("TranslationManager: Batch saved \(translationsToSave.count) translations")
                    
                    self.isTranslating = false
                    
                    // Префетчинг - вызываем напрямую performEnsureTranslation (без дебаунса)
                    if endIdx < content.paragraphs.count {
                         // Небольшая задержка, чтобы дать UI обновиться, но продолжаем цепочку
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                            self?.performEnsureTranslation(for: endIdx - 5)
                        }
                    }
                }
                
            } catch {
                print("TranslationManager: Error during translation: \(error)")
                await MainActor.run { [weak self] in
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
        let contextStart = max(0, index - 3)
        let contextEnd = index
        guard contextStart < contextEnd else { return "" }
        
        return content.paragraphs[contextStart..<contextEnd]
            .map { $0.content }
            .joined(separator: "\n\n")
    }
    
    // MARK: - SwiftData Storage
    
    private func loadFromDatabase(bookId: UUID) {
        guard let context = modelContext else { return }
        
        // Загружаем все переводы для этой книги
        let descriptor = FetchDescriptor<Translation>(
            predicate: #Predicate { $0.bookId == bookId }
        )
        
        do {
            let loadedTranslations = try context.fetch(descriptor)
            // Используем uniquingKeysWith для защиты от дубликатов (берем последнее значение)
            self.translations = Dictionary(loadedTranslations.map { ($0.paragraphId, $0.text) }, uniquingKeysWith: { (_, last) in last })
            print("TranslationManager: Loaded \(self.translations.count) translations from DB for book \(bookId)")
        } catch {
            print("Failed to load translations from DB: \(error)")
        }
    }
    
    /// ОПТИМИЗИРОВАННЫЙ Batch Save: сохраняет все переводы за один вызов context.save()
    private func saveBatchToDatabase(translations: [(UUID, String)]) {
        guard let context = modelContext, let bookId = bookId else {
            print("TranslationManager: Batch save failed - missing context or bookId")
            return
        }
        guard !translations.isEmpty else { return }
        
        // 1. Собираем все paragraphId, которые нужно сохранить
        let paragraphIds = translations.map { $0.0 }
        
        // 2. Одним запросом достаем все существующие переводы для этих ID
        let descriptor = FetchDescriptor<Translation>(
            predicate: #Predicate { $0.bookId == bookId }
        )
        
        var existingMap: [UUID: Translation] = [:]
        if let existingTranslations = try? context.fetch(descriptor) {
            for t in existingTranslations where paragraphIds.contains(t.paragraphId) {
                existingMap[t.paragraphId] = t
            }
        }
        
        // 3. Обновляем существующие или создаем новые
        for (paragraphId, text) in translations {
            if let existing = existingMap[paragraphId] {
                existing.text = text
            } else {
                let newTranslation = Translation(bookId: bookId, paragraphId: paragraphId, text: text)
                context.insert(newTranslation)
            }
        }
        
        // 4. ОДИН раз сохраняем контекст
        do {
            try context.save()
        } catch {
            print("TranslationManager: Batch DB Save Error: \(error)")
        }
    }
    
    // Сброс данных для новой книги
    func reset() {
        translations.removeAll()
        isTranslating = false
        errorMessage = nil
        lastActiveParagraphIndex = -1
        bookContent = nil
        bookId = nil
        apiKey = ""
        modelContext = nil // Context also reset
    }
    
    // Очистка только переводов (из БД тоже)
    func clearTranslations() {
        guard let context = modelContext, let bookId = bookId else { return }
        
        translations.removeAll()
        isTranslating = false
        errorMessage = nil
        
        do {
            try context.delete(model: Translation.self, where: #Predicate { $0.bookId == bookId })
            try context.save()
        } catch {
            print("Failed to clear translations from DB: \(error)")
        }
    }
}
