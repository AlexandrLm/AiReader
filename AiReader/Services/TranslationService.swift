import Foundation
import os

enum TranslationError: Error, LocalizedError {
    case invalidURL
    case noData
    case apiError(String)
    case unauthorized
    case forbidden(String)
    case rateLimited
    
    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Некорректный URL API"
        case .noData: return "Пустой ответ от сервера"
        case .apiError(let msg): return "Ошибка API: \(msg)"
        case .unauthorized: return "Необходима авторизация"
        case .forbidden(let msg): return "Доступ запрещен: \(msg)"
        case .rateLimited: return "Превышен лимит запросов. Попробуйте позже."
        }
    }
}

// MARK: - API Models

struct ProxyTranslateRequest: Sendable {
    let segments: [TranslationSegment]
    let context: String
    let target_lang: String
    let user_tier: String
    let glossary: [String: String]?
}

extension ProxyTranslateRequest: Encodable {
    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(segments, forKey: .segments)
        try container.encode(context, forKey: .context)
        try container.encode(target_lang, forKey: .target_lang)
        try container.encode(user_tier, forKey: .user_tier)
        try container.encodeIfPresent(glossary, forKey: .glossary)
    }
    
    private enum CodingKeys: String, CodingKey {
        case segments, context, target_lang, user_tier, glossary
    }
}

struct ProxyTranslateResponse: Sendable {
    let translations: [TranslationSegment]
}

extension ProxyTranslateResponse: Decodable {
    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        translations = try container.decode([TranslationSegment].self, forKey: .translations)
    }
    
    private enum CodingKeys: String, CodingKey {
        case translations
    }
}

struct TranslationSegment: Codable, Sendable {
    let id: String
    let text: String
}

actor TranslationService {
    private var translateURL: String { AppConfiguration.API.translateEndpoint }
    private let maxRetries = AppConfiguration.Translation.maxRetries
    
    func translateBatch(
        segments: [TranslationSegment],
        context: String,
        targetLanguage: String = AppConfiguration.API.defaultTargetLanguage,
        glossary: [String: String]? = nil
    ) async throws -> [TranslationSegment] {
        
        return try await withRetry(attempts: maxRetries) {
            try await self.performTranslation(
                segments: segments,
                context: context,
                targetLanguage: targetLanguage,
                glossary: glossary
            )
        }
    }
    
    private func performTranslation(
        segments: [TranslationSegment],
        context: String,
        targetLanguage: String,
        glossary: [String: String]?
    ) async throws -> [TranslationSegment] {
        
        guard let url = URL(string: translateURL) else { throw TranslationError.invalidURL }
        
        // Get authentication from RevenueCatSubscriptionManager
        let appUserID = await RevenueCatSubscriptionManager.shared.appUserID
        let deviceId = await RevenueCatSubscriptionManager.shared.deviceId
        
        // Determine user tier for model selection on proxy
        let isPro = await RevenueCatSubscriptionManager.shared.isPro
        let userTier = isPro ? "pro" : "free"
        
        let body = ProxyTranslateRequest(
            segments: segments,
            context: context,
            target_lang: targetLanguage,
            user_tier: userTier,
            glossary: glossary
        )
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 180  // LLM responses can take 1-2 minutes
        request.addValue("Bearer \(appUserID)", forHTTPHeaderField: "Authorization")
        request.addValue(deviceId, forHTTPHeaderField: "X-Device-Id")
        request.addValue(userTier, forHTTPHeaderField: "X-User-Tier")  // Also as header for easy proxy routing
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        let jsonData = try Self.encodeRequest(body)
        request.httpBody = jsonData
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
             throw TranslationError.apiError("Invalid Response")
        }
        
        if !(200...299).contains(httpResponse.statusCode) {
            let errorText = String(data: data, encoding: .utf8) ?? "Unknown"
            
            // Define user-friendly error messages based on status codes
            switch httpResponse.statusCode {
            case 401:
                throw TranslationError.unauthorized
            case 403:
                // Check if it's a known API error or an HTML proxy error
                if errorText.contains("<!DOCTYPE html>") || errorText.contains("<html") {
                    throw TranslationError.forbidden("Доступ к сервису перевода закрыт.")
                }
                throw TranslationError.forbidden(errorText)
            case 404:
                throw TranslationError.apiError("Сервис перевода временно недоступен (404).")
            case 429:
                throw TranslationError.rateLimited
            case 500...599:
                throw TranslationError.apiError("Ошибка на сервере перевода. Попробуйте позже.")
            default:
                if errorText.contains("<!DOCTYPE html>") || errorText.contains("<html") {
                    throw TranslationError.apiError("Неизвестная ошибка сервера (\(httpResponse.statusCode)).")
                }
                throw TranslationError.apiError("Код: \(httpResponse.statusCode) | \(errorText)")
            }
        }
        
        let decoded = try Self.decodeResponse(data)
        return decoded.translations
    }
    
    private static nonisolated func encodeRequest(_ request: ProxyTranslateRequest) throws -> Data {
        try JSONEncoder().encode(request)
    }
    
    private static nonisolated func decodeResponse(_ data: Data) throws -> ProxyTranslateResponse {
        try JSONDecoder().decode(ProxyTranslateResponse.self, from: data)
    }
    
    private func withRetry<T>(attempts: Int, operation: @escaping () async throws -> T) async throws -> T {
        var lastError: Error?
        
        for attempt in 1...attempts {
            do {
                return try await operation()
            } catch {
                lastError = error
                
                if error is CancellationError { throw error }
                
                // Do not retry timeout errors - server is likely still processing
                if let urlError = error as? URLError, urlError.code == .timedOut {
                    throw TranslationError.apiError("Сервер не ответил вовремя. Попробуйте позже.")
                }
                
                // Do not retry 401/403 errors as they are likely permanent until user action
                if let transError = error as? TranslationError {
                    switch transError {
                    case .unauthorized, .forbidden:
                        throw error
                    default: break
                    }
                }
                
                if attempt < attempts {
                    let delay = Double(attempt) * 1.0 // Exponential backoff: 1s, 2s, 3s...
                    try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                    Log.translation.info("Retrying translation... Attempt \(attempt + 1)")
                }
            }
        }
        
        throw lastError ?? TranslationError.apiError("Retries exhausted")
    }
}
