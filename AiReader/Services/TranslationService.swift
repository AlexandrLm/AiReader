//
//  TranslationService.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/03.
//

import Foundation

// MARK: - Models
// Models are defined in OpenRouterModels.swift

enum TranslationError: Error, LocalizedError {
    case invalidURL
    case noData
    case apiError(String)
    
    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Некорректный URL API"
        case .noData: return "Пустой ответ от сервера"
        case .apiError(let msg): return "Ошибка API: \(msg)"
        }
    }
}

// MARK: - Service
actor TranslationService {
    private let baseURL = "https://openrouter.ai/api/v1/chat/completions"
    
    // Configurable max retries
    private let maxRetries = 3
    
    func translateBatch(
        segments: [TranslationSegment],
        context: String,
        apiKey: String,
        modelId: String = "xiaomi/mimo-v2-flash:free"
    ) async throws -> [TranslationSegment] {
        
        return try await withRetry(attempts: maxRetries) {
            try await self.performTranslation(segments: segments, context: context, apiKey: apiKey, modelId: modelId)
        }
    }
    
    private func performTranslation(
        segments: [TranslationSegment],
        context: String,
        apiKey: String,
        modelId: String
    ) async throws -> [TranslationSegment] {
        
        guard let url = URL(string: baseURL) else { throw TranslationError.invalidURL }
        
        // Используем XML-формат для надежности
        let inputText = segments.map { "<t id=\"\($0.id)\">\($0.text)</t>" }.joined(separator: "\n")
        
        let prompt = """
        Ты профессиональный литературный переводчик. Твоя задача — перевести фрагмент книги на русский язык, сохраняя авторский стиль, игру слов и атмосферу.

        КОНТЕКСТ (Предыдущий текст для понимания сюжета, НЕ ПЕРЕВОДИ ЕГО):
        \(context)

        ИНСТРУКЦИИ:
        1. Переводи только текст внутри тегов <t>.
        2. Оберни перевод в тег с тем же ID: <t id="ID">Перевод</t>.
        3. Не добавляй никаких вступлений или markdown-разметки.
        4. Следи за родом и полом персонажей, опираясь на контекст.
        5. Сохраняй правильное оформление диалогов (используй тире, если это уместно).
        6. Будь последователен в транслитерации имен собственных.

        ТЕКСТ ДЛЯ ПЕРЕВОДА:
        \(inputText)
        """
        
        let body = OpenRouterRequest(
            model: modelId,
            messages: [
                OpenRouterMessage(role: "system", content: "Ты — высококлассный редактор художественной литературы. Ты адаптируешь текст так, чтобы он звучал естественно на русском языке. Ответ должен содержать только XML-теги <t id='ID'>Текст</t>."),
                OpenRouterMessage(role: "user", content: prompt)
            ]
        )
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        
        // Encode off-actor
        request.httpBody = try await encodeRequest(body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
             throw TranslationError.apiError("Invalid Response")
        }
        
        if !(200...299).contains(httpResponse.statusCode) {
            let errorText = String(data: data, encoding: .utf8) ?? "Unknown"
            
            // Special handling for rate limits to trigger specific retry delay if needed,
            // though withRetry wrapper handles generic errors, we can throw specific ones.
            if httpResponse.statusCode == 429 {
                throw TranslationError.apiError("Rate Limit (429): \(errorText)")
            }
            
            throw TranslationError.apiError("Status: \(httpResponse.statusCode) | \(errorText)")
        }
        
        // Decode off-actor
        let decoded = try await decodeResponse(data)
        
        guard let content = decoded.choices.first?.message.content else {
            throw TranslationError.noData
        }
        
        // Парсинг через Regex
        return parseXMLResponse(content)
    }
    
    // MARK: - Helpers
    private nonisolated func encodeRequest(_ request: OpenRouterRequest) async throws -> Data {
        return try encodeOpenRouterRequest(request)
    }
    
    private nonisolated func decodeResponse(_ data: Data) async throws -> OpenRouterResponse {
        return try decodeOpenRouterResponse(data)
    }
    
    // Generic retry mechanism
    private func withRetry<T>(attempts: Int, operation: @escaping () async throws -> T) async throws -> T {
        var lastError: Error?
        
        for attempt in 1...attempts {
            do {
                return try await operation()
            } catch {
                lastError = error
                
                // If it's a cancellation, don't retry
                if error is CancellationError { throw error }
                
                // Check for 429 or network errors to determine existing retry strategy
                // For now, simple exponential backoff
                if attempt < attempts {
                    let delay = Double(attempt) * 1.0 // 1s, 2s, 3s...
                    try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                    print("Retrying translation... Attempt \(attempt + 1)")
                }
            }
        }
        
        throw lastError ?? TranslationError.apiError("Retries exhausted")
    }
    
    private func parseXMLResponse(_ content: String) -> [TranslationSegment] {
        var result: [TranslationSegment] = []
        
        // Используем ((?:(?!</t>).)*), чтобы захватить всё до закрывающего тега
        let pattern = #"(?s)<t\s+id="([^"]+)">((?:(?!</t>).)*)</t>"#
        
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return []
        }
        
        let nsString = content as NSString
        let matches = regex.matches(in: content, options: [], range: NSRange(location: 0, length: nsString.length))
        
        for match in matches {
            if match.numberOfRanges == 3 {
                let idRange = match.range(at: 1)
                let textRange = match.range(at: 2)
                
                let id = nsString.substring(with: idRange)
                let text = nsString.substring(with: textRange).trimmingCharacters(in: .whitespacesAndNewlines)
                
                if !id.isEmpty && !text.isEmpty {
                    result.append(TranslationSegment(id: id, text: text))
                }
            }
        }
        
        return result
    }
    
    func translate(text: String, apiKey: String) async throws -> String {
        return "Legacy"
    }
}

// MARK: - Global Helpers (Isolation Safe)
private func encodeOpenRouterRequest(_ request: OpenRouterRequest) throws -> Data {
    return try JSONEncoder().encode(request)
}

private func decodeOpenRouterResponse(_ data: Data) throws -> OpenRouterResponse {
    return try JSONDecoder().decode(OpenRouterResponse.self, from: data)
}
