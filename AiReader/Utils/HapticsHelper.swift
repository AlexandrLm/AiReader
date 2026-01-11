import UIKit

/// Centralized manager for consistent haptic feedback.
enum Haptics {
    private static let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private static let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private static let heavyImpact = UIImpactFeedbackGenerator(style: .heavy)
    private static let softImpact = UIImpactFeedbackGenerator(style: .soft)
    private static let rigidImpact = UIImpactFeedbackGenerator(style: .rigid)
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let notification = UINotificationFeedbackGenerator()
    
    /// For small UI elements and toggles
    static func light() {
        lightImpact.impactOccurred()
    }
    
    /// For buttons and general selections
    static func medium() {
        mediumImpact.impactOccurred()
    }
    
    /// For significant actions
    static func heavy() {
        heavyImpact.impactOccurred()
    }
    
    /// For subtle confirmations
    static func soft() {
        softImpact.impactOccurred()
    }
    
    /// For precise interactions
    static func rigid() {
        rigidImpact.impactOccurred()
    }
    
    /// For picker or list item changes
    static func selection() {
        selectionGenerator.selectionChanged()
    }
    
    static func success() {
        notification.notificationOccurred(.success)
    }
    
    static func warning() {
        notification.notificationOccurred(.warning)
    }
    
    static func error() {
        notification.notificationOccurred(.error)
    }
    
    /// Call before expected interaction to reduce latency
    static func prepare() {
        lightImpact.prepare()
        mediumImpact.prepare()
        selectionGenerator.prepare()
    }
}
