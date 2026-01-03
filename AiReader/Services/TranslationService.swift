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

actor TranslationService {
    private let baseURL = "https://openrouter.ai/api/v1/chat/completions"
    
    // Используем недорогую и быструю модель (можно поменять на GPT-4o или Claude)
    // google/gemini-2.0-flash-exp:free - сейчас бесплатная в OpenRouter
    // deepseek/deepseek-chat - очень дешевая и умная
    private let model = "xiaomi/mimo-v2-flash:free" 
    
    func translate(text: String, apiKey: String) async throws -> String {
        guard let url = URL(string: baseURL) else {
            throw TranslationError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("AiReader-App", forHTTPHeaderField: "HTTP-Referer")
        
        let prompt = """
        Переведи следующий художественный текст на русский язык. 
        Сохраняй стиль автора, форматирование и разбиение на абзацы. 
        Не добавляй никаких вступлений типа "Вот перевод", только сам текст.
        
        Текст:
        \(text)
        """
        
        let body = OpenRouterRequest(
            model: model,
            messages: [Message(role: "user", content: prompt)]
        )
        
        request.httpBody = try JSONEncoder().encode(body)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        if let httpResponse = response as? HTTPURLResponse, !(200...299).contains(httpResponse.statusCode) {
            // Попытка прочитать ошибку из тела
            let errorText = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw TranslationError.apiError("Status \(httpResponse.statusCode): \(errorText)")
        }
        
        let decoded = try JSONDecoder().decode(OpenRouterResponse.self, from: data)
        guard let result = decoded.choices.first?.message.content else {
            throw TranslationError.noData
        }
        
        return result
    }
}