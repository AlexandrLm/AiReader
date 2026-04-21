import Foundation
import Combine

/// Режим отображения перевода в ридере
enum TranslationDisplayMode: String, CaseIterable, Codable {
    /// Только оригинальный текст (перевод отключён)
    case off = "off"
    
    /// Заменить оригинал переводом (текущее поведение)
    case replace = "replace"
    
    /// Показать оригинал и перевод параллельно
    case parallel = "parallel"
    
    var displayName: String {
        switch self {
        case .off: return "Оригинал"
        case .replace: return "Перевод"
        case .parallel: return "Оба"
        }
    }
    
    var icon: String {
        switch self {
        case .off: return "doc.text"
        case .replace: return "globe"
        case .parallel: return "rectangle.split.1x2"
        }
    }
}
