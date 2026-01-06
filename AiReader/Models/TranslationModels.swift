//
//  TranslationModels.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/06.
//

import Foundation

// Isolated structs for API communication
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
