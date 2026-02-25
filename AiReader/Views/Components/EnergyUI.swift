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

