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
        textView.textContainer.lineBreakMode = .byWordWrapping
        textView.textContainer.maximumNumberOfLines = 0
        textView.backgroundColor = backgroundColor
        textView.clipsToBounds = true
        
        return textView
    }
    
    func updateUIView(_ uiView: UITextView, context: Context) {
        uiView.attributedText = attributedText
        
        // Enforce alignment from the paragraph style
        if attributedText.length > 0,
           let paragraphStyle = attributedText.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle {
            uiView.textAlignment = paragraphStyle.alignment
        }
        
        uiView.backgroundColor = backgroundColor
        uiView.invalidateIntrinsicContentSize()
    }
}
