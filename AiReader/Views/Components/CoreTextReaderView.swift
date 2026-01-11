import SwiftUI
import UIKit

struct CoreTextReaderView: UIViewRepresentable {
    let page: RenderPage
    let theme: ReaderTheme
    var onTap: ((Int, UUID?) -> Void)?
    
    func makeUIView(context: Context) -> _PageTextView {
        let view = _PageTextView(usingTextLayoutManager: true)
        view.isEditable = false
        view.isSelectable = true
        view.isScrollEnabled = false
        view.backgroundColor = UIColor(theme.backgroundColor)
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)
        
        return view
    }
    
    func updateUIView(_ uiView: _PageTextView, context: Context) {
        uiView.backgroundColor = UIColor(theme.backgroundColor)
        context.coordinator.page = page
        context.coordinator.onTap = onTap
        
        let charRange = page.range
        if charRange.location + charRange.length <= page.textStorage.length {
            let pageText = page.textStorage.attributedSubstring(from: charRange)
            if uiView.attributedText != pageText {
                uiView.attributedText = pageText
            }
        }
        
        uiView.textContainerInset = page.contentInsets
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }
    
    class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var page: RenderPage?
        var onTap: ((Int, UUID?) -> Void)?
        
        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let page = page, let textView = gesture.view as? UITextView, let onTap = onTap else { return }
            
            let point = gesture.location(in: textView)
            
            if let tapPosition = textView.closestPosition(to: point) {
                let location = textView.offset(from: textView.beginningOfDocument, to: tapPosition)
                let globalIndex = page.range.location + location
                
                if globalIndex < page.textStorage.length {
                    let paragraphId = page.textStorage.attribute(.paragraphId, at: globalIndex, effectiveRange: nil) as? UUID
                    onTap(globalIndex, paragraphId)
                } else {
                    onTap(-1, nil)
                }
            } else {
                onTap(-1, nil)
            }
        }
        
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            return true
        }
    }
}

class _PageTextView: UITextView {
}
