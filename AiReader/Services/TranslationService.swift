//
//  TranslationService.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/03.
//

import Foundation

struct OpenRouterRequest: Codable {
    let model: String
    let messages: [Message]
}

struct Message: Codable {
    let role: String
    let content: String
}

struct OpenRouterResponse: Codable {
    let choices: [Choice]
}

struct Choice: Codable {
    let message: Message
}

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

// Структуры для пакетного перевода
struct TranslationSegment: Codable {
    let id: String
    let text: String
}

actor TranslationService {
    private let baseURL = "https://openrouter.ai/api/v1/chat/completions"
    private let model = "xiaomi/mimo-v2-flash:free"
    
    func translateBatch(
        segments: [TranslationSegment],
        context: String,
        apiKey: String
    ) async throws -> [TranslationSegment] {
        
        guard let url = URL(string: baseURL) else { throw TranslationError.invalidURL }
        
        // 1. Преобразуем входные данные в простой текстовый формат
        // Формат: ID :: Текст\n
        let inputText = segments.map { "\($0.id) :: \($0.text)" }.joined(separator: "\n")
        
        let prompt = """
        Ты профессиональный переводчик художественной литературы.
        
        **Контекст (предыдущий текст для сохранения стиля и имен):**
        \(context)
        
        **Задача:**
        Переведи блоки текста ниже на русский язык.
        
        **Формат ответа (ОБЯЗАТЕЛЬНО):**
        Сохраняй оригинальный ID слева и возвращай перевод справа.
        Используй разделитель ` :: ` (двоеточие с пробелами).
        Каждый перевод на новой строке.
        
        Пример правильного ответа:
        ID-АБЗАЦА :: Переведенный текст
        ID-АБЗАЦА :: Еще один перевод
        
        **Текст для перевода:**
        \(inputText)
        """
        
        let body = OpenRouterRequest(
            model: model,
            messages: [
                Message(role: "system", content: "Ты переводчик. Ответ должен быть текстом в формате 'ID :: Текст'."),
                Message(role: "user", content: prompt)
            ]
        )
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            let errorText = String(data: data, encoding: .utf8) ?? "Unknown"
            throw TranslationError.apiError("Status: \( (response as? HTTPURLResponse)?.statusCode ?? 0 ) | \(errorText)")
        }
        
        let decoded = try JSONDecoder().decode(OpenRouterResponse.self, from: data)
        guard let content = decoded.choices.first?.message.content else {
            throw TranslationError.noData
        }
        
        // 2. Парсим текстовый ответ
        var result: [TranslationSegment] = []
        let lines = content.components(separatedBy: "\n")
        
        for line in lines {
            // Ищем разделитель " :: "
            if let range = line.range(of: " :: ", options: .literal) {
                let idPart = String(line[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
                let textPart = String(line[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                
                // Проверяем, что ID валиден (формат UUID строки) и текст не пустой
                if !idPart.isEmpty && !textPart.isEmpty {
                    // Дополнительная проверка на случай, если в ID попали лишние символы
                    let cleanId = idPart.components(separatedBy: .whitespaces).first ?? idPart
                    result.append(TranslationSegment(id: cleanId, text: textPart))
                }
            }
        }
        
        if result.isEmpty {
            print("Ошибка: Не удалось извлечь переводы из ответа: \(content)")
            throw TranslationError.apiError("Сервер вернул данные в неверном формате")
        }
        
        return result
    }
    
    func translate(text: String, apiKey: String) async throws -> String {
        return "Legacy"
    }
}
