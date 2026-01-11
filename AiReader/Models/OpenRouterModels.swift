import Foundation

struct OpenRouterRequest: Codable, Sendable {
    let model: String
    let messages: [OpenRouterMessage]
}

struct OpenRouterMessage: Codable, Sendable {
    let role: String
    let content: String
}

struct OpenRouterResponse: Codable, Sendable {
    let choices: [OpenRouterChoice]
}

struct OpenRouterChoice: Codable, Sendable {
    let message: OpenRouterMessage
}

struct TranslationSegment: Codable, Sendable {
    let id: String
    let text: String
}
