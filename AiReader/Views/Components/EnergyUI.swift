import SwiftUI

// MARK: - EnergyColor UI Extension

extension EnergyColor {
    var primary: String {
        switch self {
        case .critical: return "#FF4444"
        case .warning: return "#FFB800"
        case .good: return "#44DD44"
        case .pro: return "#9D4EDD"
        }
    }
    
    var secondary: String {
        switch self {
        case .critical: return "#CC0000"
        case .warning: return "#CC9500"
        case .good: return "#22AA22"
        case .pro: return "#7B2CBF"
        }
    }
}

// MARK: - BankLevel UI Extension

extension BankLevel {
    /// Icon for the level
    var icon: String {
        switch self {
        case .bronze: return "🥉"
        case .silver: return "🥈"
        case .gold: return "🥇"
        case .diamond: return "💎"
        }
    }
    
    /// Primary color hex
    var primaryColor: String {
        switch self {
        case .bronze: return "#CD7F32"
        case .silver: return "#C0C0C0"
        case .gold: return "#FFD700"
        case .diamond: return "#B9F2FF"
        }
    }
    
    /// Secondary color hex
    var secondaryColor: String {
        switch self {
        case .bronze: return "#8B4513"
        case .silver: return "#808080"
        case .gold: return "#DAA520"
        case .diamond: return "#4169E1"
        }
    }
}
