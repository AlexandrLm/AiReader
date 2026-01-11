//
//  HapticsHelper.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/11.
//

import UIKit

/// Centralized haptic feedback manager for consistent tactile responses.
enum Haptics {
    
    // MARK: - Feedback Generators (Lazy Initialized)
    
    private static let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private static let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private static let heavyImpact = UIImpactFeedbackGenerator(style: .heavy)
    private static let softImpact = UIImpactFeedbackGenerator(style: .soft)
    private static let rigidImpact = UIImpactFeedbackGenerator(style: .rigid)
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let notification = UINotificationFeedbackGenerator()
    
    // MARK: - Public API
    
    /// Light tap feedback - for small UI elements, toggles
    static func light() {
        lightImpact.impactOccurred()
    }
    
    /// Medium tap feedback - for buttons, selections
    static func medium() {
        mediumImpact.impactOccurred()
    }
    
    /// Heavy tap feedback - for significant actions
    static func heavy() {
        heavyImpact.impactOccurred()
    }
    
    /// Soft feedback - for subtle confirmations
    static func soft() {
        softImpact.impactOccurred()
    }
    
    /// Rigid feedback - for precise interactions
    static func rigid() {
        rigidImpact.impactOccurred()
    }
    
    /// Selection tick - for picker/list item changes
    static func selection() {
        selectionGenerator.selectionChanged()
    }
    
    /// Success notification
    static func success() {
        notification.notificationOccurred(.success)
    }
    
    /// Warning notification
    static func warning() {
        notification.notificationOccurred(.warning)
    }
    
    /// Error notification
    static func error() {
        notification.notificationOccurred(.error)
    }
    
    // MARK: - Prepare (for latency-sensitive interactions)
    
    /// Call before expected interaction to reduce latency
    static func prepare() {
        lightImpact.prepare()
        mediumImpact.prepare()
        selectionGenerator.prepare()
    }
}
