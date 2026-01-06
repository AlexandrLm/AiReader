//
//  JustifiedText.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import SwiftUI
import UIKit

struct JustifiedText: UIViewRepresentable {
    var text: String
    var fontSize: Double
    var fontDesign: ReaderFont
    var lineSpacing: Double
    var textColor: Color
    var width: CGFloat
    
    func makeUIView(context: Context) -> UILabel {
        let label = UILabel()
        label.numberOfLines = 0
        label.textAlignment = .justified
        label.lineBreakMode = .byWordWrapping
        label.allowsDefaultTighteningForTruncation = true
        return label
    }
    
    func updateUIView(_ uiView: UILabel, context: Context) {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = CGFloat(lineSpacing)
        paragraphStyle.alignment = .justified
        // Hyphenation factor for better block text
        paragraphStyle.hyphenationFactor = 1.0
        
        let attributes: [NSAttributedString.Key: Any] = [
            .font: getUIFont(),
            .foregroundColor: UIColor(textColor),
            .paragraphStyle: paragraphStyle
        ]
        
        uiView.attributedText = NSAttributedString(string: text, attributes: attributes)
        uiView.preferredMaxLayoutWidth = width
    }
    
    private func getUIFont() -> UIFont {
        let size = CGFloat(fontSize)
        switch fontDesign {
        case .serif:
            if let descriptor = UIFont.systemFont(ofSize: size).fontDescriptor.withDesign(.serif) {
                return UIFont(descriptor: descriptor, size: size)
            }
            return UIFont.systemFont(ofSize: size)
        case .rounded:
            if let descriptor = UIFont.systemFont(ofSize: size).fontDescriptor.withDesign(.rounded) {
                return UIFont(descriptor: descriptor, size: size)
            }
            return UIFont.systemFont(ofSize: size)
        case .system:
            return UIFont.systemFont(ofSize: size)
        }
    }
}
