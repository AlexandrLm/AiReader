//
//  TranslationManager.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/03.
//

import Foundation
import SwiftUI
import Combine

@MainActor
class TranslationManager: ObservableObject {
    @Published var translations: [UUID: String] = [:] // Кэш: ID абзаца -> Перевод
    @Published var isTranslating = false
    @Published var errorMessage: String?
    @Published var lastActiveParagraphIndex: Int = -1
    
    private let service = TranslationService()
    private var bookId: UUID?
    private var bookContent: BookContent?
    private var apiKey: String = ""
    private var modelId: String = "xiaomi/mimo-v2-flash:free"
    
    // ОПТИМИЗАЦИЯ: Троттлинг запросов
    private var lastRequestTime: Date = .distantPast
    
    // Размер пачки в символах для перевода (оптимально для LLM)
    // ~2500 символов дает хороший баланс между контекстом и скоростью
    private let maxBatchChars = 2500
    
    init() {}
    
    // Инициализация с данными книги
    func configure(bookId: UUID, content: BookContent, apiKey: String, modelId: String = "xiaomi/mimo-v2-flash:free") {
        self.bookId = bookId
        self.bookContent = content
        self.apiKey = apiKey
        self.modelId = modelId
        loadCache()
    }
    
    // Основная функция: Проверка и запуск перевода для позиции
    func ensureTranslation(for currentIndex: Int) {
        guard !apiKey.isEmpty, let content = bookContent else { return }
        guard !isTranslating else { return }
        
        // ОПТИМИЗАЦИЯ: Не проверяем чаще, чем раз в 0.3 секунды, если уже идет перевод
        // или если мы просто скроллим (защита от микро-фризов)
        let now = Date()
        if now.timeIntervalSince(lastRequestTime) < 0.3 {
            return
        }
        lastRequestTime = now
        
        self.lastActiveParagraphIndex = currentIndex
        
        // 1. Проверяем, есть ли "запас" переведенных параграфов впереди
        // Согласно плану: если currentIndex > totalTranslatedIndex - 40, нужно подгружать
        let lastTranslatedIndex = getLastTranslatedIndex()
        let bufferThreshold = 40 // Порог буфера
        
        // Если текущий индекс опережает последний переведенный меньше чем на 40 параграфов
        // ИЛИ если текущий параграф уже переведен и запас достаточен
        if lastTranslatedIndex > currentIndex + bufferThreshold {
            return // Запас достаточен, ничего не делаем
        }
        
        // 2. Проверяем, не переведен ли текущий кусок локально
        if isBatchTranslated(from: currentIndex, count: 10) {
            // Но если запас в конце стека мал, всё равно запускаем фоново
            if lastTranslatedIndex < content.paragraphs.count - bufferThreshold {
                // Продолжаем переводе в фоне
            } else {
                return
            }
        }
        
        // 3. Определяем границы пачки
        // Начинаем поиск с начала "дыры" в переводе
        let startIdx = findFirstUntranslatedIndex(startingFrom: max(0, currentIndex - 3))
        
        guard startIdx != -1 else { return }
        
        // 4. Собираем сегменты для перевода (накапливаем по символам)
        var segments: [Paragraph] = []
        var totalChars = 0
        
        for i in startIdx..<content.paragraphs.count {
            let para = content.paragraphs[i]
            let paraLength = para.content.count
            
            // Пропускаем пустые параграфы
            guard !para.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            
            // Проверяем, не превысим ли лимит символов (с небольшим запасом)
            if totalChars + paraLength > maxBatchChars && !segments.isEmpty {
                break
            }
            
            segments.append(para)
            totalChars += paraLength
            
            // Ограничиваем также максимальным количеством абзацев (защита от зависания)
            if segments.count >= 20 {
                break
            }
        }
        
        guard !segments.isEmpty else { return }
        
        let endIdx = startIdx + segments.count
        
        // 5. Собираем контекст (предыдущие 3 абзаца)
        let context = getContext(before: startIdx, content: content)
        
        isTranslating = true
        errorMessage = nil
        
        Task {
            do {
                let translatedSegments = try await service.translateBatch(
                    segments: segments.map { TranslationSegment(id: $0.id.uuidString, text: $0.content) },
                    context: context,
                    apiKey: apiKey,
                    modelId: modelId
                )
                
                await MainActor.run { [weak self] in
                    guard let self = self else { return }
                    
                    // ВАЛИДАЦИЯ: Отключили строгую проверку количества.
                    // LLM может объединять или разделять параграфы, или галлюцинировать.
                    // Мы доверяем ID. Если ID совпадает - берем.
                    print("Received \(translatedSegments.count) segments for batch of \(segments.count). Sent IDs: \(segments.prefix(3).map { $0.id.uuidString })...")
                    
                    if translatedSegments.count != segments.count {
                        print("Warning: Requested \(segments.count) segments, got \(translatedSegments.count). Processing matches.")
                    }
                    
                    // Если вообще ничего не вернулось (или 0 валидных), это проблема
                    if translatedSegments.isEmpty {
                         // Не очищаем translations, просто говорим об ошибке
                         // Можно добавить счетчик ошибок, чтобы не спамить
                         print("TranslationManager: Empty translation response")
                         self.isTranslating = false
                         return
                    }
                    
                    // Обновляем словарь
                    for segment in translatedSegments {
                        if let uuid = UUID(uuidString: segment.id) {
                            self.translations[uuid] = segment.text
                        } else {
                            print("Failed to parse UUID from ID: \(segment.id)")
                        }
                    }
                    
                    self.isTranslating = false
                    self.saveCache()
                    
                    // Автоматический запуск следующей пачки (префетчинг)
                    // Если мы только что перевели пачку и пользователь может нуждаться в следующей
                    if endIdx < content.paragraphs.count {
                        // Небольшая пауза, чтобы не спамить
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                            self?.ensureTranslation(for: endIdx - 5)
                        }
                    }
                }
                
            } catch {
                await MainActor.run { [weak self] in
                    self?.errorMessage = error.localizedDescription
                    self?.isTranslating = false
                    print("TranslationManager Error: \(error)")
                }
            }
        }
    }
    
    // Проверка: переведена ли пачка вокруг индекса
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
    
    // Получить индекс последнего успешно переведенного параграфа (от начала книги)
    private func getLastTranslatedIndex() -> Int {
        guard let content = bookContent else { return -1 }
        
        var lastIdx = -1
        for (idx, para) in content.paragraphs.enumerated() {
            // Если параграф пустой, считаем его "как бы переведенным" (пропускаем)
            if para.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                // Если мы еще не встречали переведенных, или уже встречали,
                // пустой параграф не должен прерывать цепочку "переведенности".
                // Просто двигаем индекс, если предыдущий был переведен (или это начало).
                if lastIdx == idx - 1 || lastIdx == -1 {
                    lastIdx = idx
                }
                continue
            }
            
            if translations[para.id] != nil {
                lastIdx = idx
            } else {
                break // Прерываем при первом непереведенном (предполагаем последовательность)
            }
        }
        return lastIdx
    }
    
    // Поиск первого непереведенного абзаца
    private func findFirstUntranslatedIndex(startingFrom index: Int) -> Int {
        guard let content = bookContent else { return -1 }
        guard index < content.paragraphs.count else { return -1 }
        
        for i in index..<content.paragraphs.count {
            // Игнорируем пустые
            if content.paragraphs[i].content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                continue
            }
            
            if translations[content.paragraphs[i].id] == nil {
                return i
            }
        }
        return -1 // Все переведено
    }
    
    // Формирование контекста (скользящее окно)
    private func getContext(before index: Int, content: BookContent) -> String {
        let contextStart = max(0, index - 3)
        let contextEnd = index
        guard contextStart < contextEnd else { return "" }
        
        return content.paragraphs[contextStart..<contextEnd]
            .map { $0.content }
            .joined(separator: "\n\n")
    }
    
    // MARK: - Persistence
    
    private var cacheURL: URL? {
        guard let bookId = bookId else { return nil }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("trans_cache_\(bookId.uuidString).json")
    }
    
    private func saveCache() {
        guard let url = cacheURL else { return }
        // Конвертируем UUID -> String для JSON
        let dict = Dictionary(uniqueKeysWithValues: translations.map { ($0.key.uuidString, $0.value) })
        
        if let data = try? JSONEncoder().encode(dict) {
            try? data.write(to: url)
        }
    }
    
    private func loadCache() {
        guard let url = cacheURL, let data = try? Data(contentsOf: url) else { return }
        guard let stringKeyDict = try? JSONDecoder().decode([String: String].self, from: data) else { return }
        
        self.translations = Dictionary(uniqueKeysWithValues: stringKeyDict.compactMap {
            guard let uuid = UUID(uuidString: $0.key) else { return nil }
            return (uuid, $0.value)
        })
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
    }
    
    // Очистка только переводов (для смены модели)
    func clearTranslations() {
        translations.removeAll()
        isTranslating = false
        errorMessage = nil
        if let url = cacheURL {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
