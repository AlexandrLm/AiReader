//
//  JustifiedText.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import SwiftUI
import UIKit

struct JustifiedText: UIViewRepresentable {
    var attributedText: NSAttributedString
    var backgroundColor: UIColor = .clear
    
    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.isEditable = false
        textView.isScrollEnabled = false
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.textContainer.widthTracksTextView = true
        textView.backgroundColor = backgroundColor
        
        return textView
    }
    
    func updateUIView(_ uiView: UITextView, context: Context) {
        // Force update every time to ensure layout changes (like frame width) trigger re-render
        uiView.attributedText = attributedText
        
        // Explicitly enforce alignment from the paragraph style
        if let paragraphStyle = attributedText.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle {
            uiView.textAlignment = paragraphStyle.alignment
        }
        
        uiView.backgroundColor = backgroundColor
    }
}
