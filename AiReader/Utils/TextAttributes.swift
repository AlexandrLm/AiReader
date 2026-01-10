//
//  TextAttributes.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import UIKit
import SwiftUI

/// Centralized source of truth for text attributes.
/// Ensures that PaginationService (calculation) and JustifiedText (rendering)
/// use mathematically identical properties.
struct TextAttributes {
    
    // MARK: - Main API
    
    nonisolated static func getAttributes(
        for type: ParagraphType,
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double,
        alignment: NSTextAlignment = .justified
    ) -> [NSAttributedString.Key: Any] {
        
        let font = getUIFont(size: fontSize, design: fontDesign, type: type)
        let paragraphStyle = NSMutableParagraphStyle()
        
        // Basic Spacing
        paragraphStyle.lineSpacing = CGFloat(lineSpacing)
        paragraphStyle.paragraphSpacing = CGFloat(paragraphSpacing)
        
        // Alignment
        // Headers are usually centered. Text is justified (or as requested).
        if type == .header {
            paragraphStyle.alignment = .center
        } else {
            paragraphStyle.alignment = alignment
        }
        
        // Line Breaking
        paragraphStyle.lineBreakMode = .byWordWrapping
        
        // Advanced Typography
        if type == .text {
            // Indentation for first line of paragraph
            paragraphStyle.firstLineHeadIndent = CGFloat(fontSize * 1.5)
            
            // Hyphenation
            paragraphStyle.hyphenationFactor = 0.8
        }
        
        return [
            .font: font,
            .paragraphStyle: paragraphStyle,
            // .foregroundColor can be added by the caller, or here if passed.
            // Keeping it out allows Calculation to be color-agnostic.
        ]
    }
    
    // MARK: - Convenience Methods (NEW)
    
    /// Creates attributes with color included
    nonisolated static func getAttributes(
        for type: ParagraphType,
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double,
        alignment: NSTextAlignment = .justified,
        textColor: UIColor
    ) -> [NSAttributedString.Key: Any] {
        var attrs = getAttributes(
            for: type,
            fontSize: fontSize,
            fontDesign: fontDesign,
            lineSpacing: lineSpacing,
            paragraphSpacing: paragraphSpacing,
            alignment: alignment
        )
        attrs[.foregroundColor] = textColor
        return attrs
    }
    
    /// Creates attributes from ReaderSettings
    nonisolated static func getAttributes(
        for type: ParagraphType,
        settings: ReaderSettings,
        alignment: NSTextAlignment = .justified,
        textColor: UIColor? = nil
    ) -> [NSAttributedString.Key: Any] {
        var attrs = getAttributes(
            for: type,
            fontSize: settings.fontSize,
            fontDesign: settings.fontDesign,
            lineSpacing: settings.lineSpacing,
            paragraphSpacing: settings.paragraphSpacing,
            alignment: alignment
        )
        if let color = textColor {
            attrs[.foregroundColor] = color
        }
        return attrs
    }
    
    // MARK: - Font Logic
    
    nonisolated static func getUIFont(size: Double, design: ReaderFont, type: ParagraphType) -> UIFont {
        var baseSize = CGFloat(size)
        var weight: UIFont.Weight = .regular
        
        if type == .header {
            baseSize *= 1.5
            weight = .bold
        } else if type == .subtitle {
            baseSize *= 1.2
            weight = .semibold
        }
        
        switch design {
        case .serif:
            if let descriptor = UIFont.systemFont(ofSize: baseSize).fontDescriptor.withDesign(.serif) {
                return UIFont(descriptor: descriptor, size: baseSize).withWeight(weight)
            }
        case .rounded:
            if let descriptor = UIFont.systemFont(ofSize: baseSize).fontDescriptor.withDesign(.rounded) {
                 return UIFont(descriptor: descriptor, size: baseSize).withWeight(weight)
            }
        case .system:
            break
        }
        
        return UIFont.systemFont(ofSize: baseSize, weight: weight)
    }
}

// Helper for weight
private extension UIFont {
     func withWeight(_ weight: UIFont.Weight) -> UIFont {
        var attributes = fontDescriptor.fontAttributes
        var traits = (attributes[.traits] as? [UIFontDescriptor.TraitKey: Any]) ?? [:]
        
        traits[.weight] = weight
        attributes[.traits] = traits
        
        let descriptor = UIFontDescriptor(fontAttributes: attributes)
        return UIFont(descriptor: descriptor, size: pointSize)
    }
}
