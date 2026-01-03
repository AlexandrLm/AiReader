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
    
    // Размер пачки абзацев для перевода
    private let batchSize = 20
    
    init() {}
    
    // Инициализация с данными книги
    func configure(bookId: UUID, content: BookContent, apiKey: String) {
        self.bookId = bookId
        self.bookContent = content
        self.apiKey = apiKey
        loadCache()
    }
    
    // Основная функция: Проверка и запуск перевода для позиции
    func ensureTranslation(for currentIndex: Int) {
        guard !apiKey.isEmpty, let content = bookContent, let bookId = bookId else { return }
        guard !isTranslating else { return }
        
        self.lastActiveParagraphIndex = currentIndex
        
        // 1. Проверяем, переведен ли текущий кусок и есть ли запас
        if isBatchTranslated(from: currentIndex, count: 10) {
            return
        }
        
        // 2. Определяем границы пачки
        // Начинаем поиск с начала "дыры" в переводе
        let startIdx = findFirstUntranslatedIndex(startingFrom: max(0, currentIndex - 3))
        
        guard startIdx != -1 else { return }
        
        // 3. Собираем сегменты для перевода
        let endIdx = min(startIdx + batchSize, content.paragraphs.count)
        let segments = content.paragraphs[startIdx..<endIdx]
            .filter { $0.content.trimmingCharacters(in: .whitespaces).isEmpty == false }
        
        guard !segments.isEmpty else { return }
        
        // 4. Собираем контекст (предыдущие 3 абзаца)
        let context = getContext(before: startIdx, content: content)
        
        isTranslating = true
        errorMessage = nil
        
        Task {
            do {
                let translatedSegments = try await service.translateBatch(
                    segments: segments.map { TranslationSegment(id: $0.id.uuidString, text: $0.content) },
                    context: context,
                    apiKey: apiKey
                )
                
                await MainActor.run {
                    // Обновляем словарь
                    for segment in translatedSegments {
                        if let uuid = UUID(uuidString: segment.id) {
                            self.translations[uuid] = segment.text
                        }
                    }
                    
                    self.isTranslating = false
                    self.saveCache()
                    
                    // Автоматический запуск следующей пачки (префетчинг)
                    // Если мы только что перевели пачку и пользователь может нуждаться в следующей
                    if endIdx < content.paragraphs.count {
                        // Небольшая пауза, чтобы не спамить
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            self.ensureTranslation(for: endIdx - 5)
                        }
                    }
                }
                
            } catch {
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                    self.isTranslating = false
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
    
    // Поиск первого непереведенного абзаца
    private func findFirstUntranslatedIndex(startingFrom index: Int) -> Int {
        guard let content = bookContent else { return -1 }
        guard index < content.paragraphs.count else { return -1 }
        
        for i in index..<content.paragraphs.count {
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
}
