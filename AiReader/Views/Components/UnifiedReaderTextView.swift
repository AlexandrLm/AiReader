import SwiftUI
import UIKit

/// A unified text view for scroll reading mode using UITextView with TextKit 2.
///
/// Performance optimizations:
/// - Lightweight updateUIView to ensure smooth scrolling
/// - Asynchronous text updates
/// - Debounced scroll position tracking
struct UnifiedReaderTextView: UIViewRepresentable {
    let attributedText: NSAttributedString
    let theme: ReaderTheme
    let contentInsets: UIEdgeInsets
    let currentParagraphIndex: Int
    let paragraphRanges: [NSRange]
    var onScrollPositionChanged: ((Int) -> Void)?
    var navigationTarget: Int?
    var onTap: ((Int, UUID?) -> Void)?
    var onAddToGlossary: ((String) -> Void)?
    var onTranslateSelection: ((String) -> Void)?
    var onGlossaryTap: ((String) -> Void)?
    
    func makeUIView(context: Context) -> ReaderUITextView {
        let textView = ReaderUITextView(usingTextLayoutManager: true)
        textView.isHidden = false // Ensure visibility
        textView.isEditable = false
        textView.isSelectable = true
        textView.showsVerticalScrollIndicator = true
        textView.showsHorizontalScrollIndicator = false
        textView.textContainerInset = contentInsets
        textView.textContainer.lineFragmentPadding = 0
        textView.textContainer.lineBreakMode = .byWordWrapping
        textView.backgroundColor = UIColor(theme.backgroundColor)
        textView.delegate = context.coordinator
        textView.attributedText = attributedText
        
        context.coordinator.lastTextLength = attributedText.length
        
        textView.isPagingEnabled = false
        textView.alwaysBounceVertical = true
        textView.alwaysBounceHorizontal = false
        textView.decelerationRate = .fast
        
        // Custom Interaction
        textView.onCustomTranslate = { text in
             context.coordinator.parent.onTranslateSelection?(text)
        }
        
        textView.onAddToGlossary = { text in
            context.coordinator.parent.onAddToGlossary?(text)
        }
        
        let tapGesture = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tapGesture.delegate = context.coordinator
        textView.addGestureRecognizer(tapGesture)
        
        return textView
    }
    

    
    func updateUIView(_ uiView: ReaderUITextView, context: Context) {
        // CRITICAL: Keep this function as lightweight as possible to avoid blocking scrolling!
        context.coordinator.parent = self
        
        let newBgColor = UIColor(theme.backgroundColor)
        if uiView.backgroundColor != newBgColor {
            uiView.backgroundColor = newBgColor
        }
        
        let newLength = attributedText.length
        // Check if text object changed (new instance) or length changed
        let textChanged = attributedText !== context.coordinator.lastAttributedText || newLength != context.coordinator.lastTextLength
        
        if textChanged {
            context.coordinator.lastAttributedText = attributedText
            context.coordinator.lastTextLength = newLength
            
            let textToUpdate = attributedText
            DispatchQueue.main.async {
                uiView.attributedText = textToUpdate
                
                // Fix: Anchor to the current paragraph index instead of relative percentage
                // This prevents the view from "jumping" when content above expands
                if context.coordinator.parent.currentParagraphIndex >= 0 {
                    context.coordinator.restoreScrollPosition(to: context.coordinator.parent.currentParagraphIndex, in: uiView)
                }
            }
        }
        
        if let target = navigationTarget, 
           target >= 0, 
           target < paragraphRanges.count,
           target != context.coordinator.lastNavigationTarget {
            
            context.coordinator.lastNavigationTarget = target
            DispatchQueue.main.async {
                self.navigateSmooth(to: target, in: uiView)
            }
        }
    }
    
    private func navigateSmooth(to paragraphIndex: Int, in textView: UITextView) {
        guard paragraphIndex < paragraphRanges.count else { return }
        let range = paragraphRanges[paragraphIndex]
        
        guard range.location < textView.attributedText.length else { return }
        
        guard let layoutManager = textView.textLayoutManager,
              let storage = layoutManager.textContentManager as? NSTextContentStorage else {
            return
        }
        
        let documentStart = storage.documentRange.location
        guard let targetLocation = storage.location(documentStart, offsetBy: range.location) else {
            return
        }
        
        var targetRect: CGRect? = nil
        layoutManager.enumerateTextLayoutFragments(
            from: targetLocation,
            options: [.ensuresLayout]
        ) { fragment in
            targetRect = fragment.layoutFragmentFrame
            return false
        }
        
        if let rect = targetRect {
            let targetY = max(0, rect.origin.y + textView.textContainerInset.top - 20)
            let maxY = max(0, textView.contentSize.height - textView.bounds.height)
            let clampedY = min(targetY, maxY)
            
            UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut]) {
                textView.contentOffset = CGPoint(x: 0, y: clampedY)
            }
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }
    
    class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: UnifiedReaderTextView
        var lastReportedIndex: Int = -1
        var lastTextLength: Int = 0
        weak var lastAttributedText: NSAttributedString?
        var lastNavigationTarget: Int = -1
        
        private var scrollReportWorkItem: DispatchWorkItem?
        private let scrollReportDelay: TimeInterval = 0.15
        
        init(parent: UnifiedReaderTextView) {
            self.parent = parent
        }
        
        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let textView = gesture.view as? ReaderUITextView else { return }
            
            let point = gesture.location(in: textView)
            
            // Show ripple effect for visual feedback
            textView.showRipple(at: point)
            
            if let tapPosition = textView.closestPosition(to: point),
               let range = textView.tokenizer.rangeEnclosingPosition(
                   tapPosition,
                   with: .character,
                   inDirection: UITextDirection(rawValue: UITextLayoutDirection.right.rawValue)
               ) {
                let location = textView.offset(from: textView.beginningOfDocument, to: range.start)
                
                var paragraphId: UUID?
                if location < textView.attributedText.length {
                    paragraphId = textView.attributedText.attribute(
                        .paragraphId,
                        at: location,
                        effectiveRange: nil
                    ) as? UUID
                }
                
                // NEW: Handle Glossary Tap
                if let glossaryTerm = textView.attributedText.attribute(.glossaryTerm, at: location, effectiveRange: nil) as? String {
                    parent.onGlossaryTap?(glossaryTerm)
                    return // Skip the standard toggle controls logic
                }
                
                parent.onTap?(location, paragraphId)
            } else {
                parent.onTap?(-1, nil)
            }
        }
        
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            return true
        }
        
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            scrollReportWorkItem?.cancel()
            
            let workItem = DispatchWorkItem { [weak self] in
                self?.reportScrollPosition(scrollView)
            }
            scrollReportWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + scrollReportDelay, execute: workItem)
        }
        
        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            lastNavigationTarget = -1
        }
        
        private func reportScrollPosition(_ scrollView: UIScrollView) {
            guard let textView = scrollView as? UITextView,
                  !parent.paragraphRanges.isEmpty else {
                return
            }
            
            let searchY = scrollView.contentOffset.y + parent.contentInsets.top + 40
            let searchPoint = CGPoint(x: 20, y: searchY)
            
            if let tapPosition = textView.closestPosition(to: searchPoint) {
                let location = textView.offset(from: textView.beginningOfDocument, to: tapPosition)
                
                if let index = binarySearchRange(containing: location, in: parent.paragraphRanges) {
                    if index != parent.currentParagraphIndex && index != lastReportedIndex {
                        lastReportedIndex = index
                        parent.onScrollPositionChanged?(index)
                    }
                }
            }
        }
        
        private func binarySearchRange(containing location: Int, in ranges: [NSRange]) -> Int? {
            var low = 0
            var high = ranges.count - 1
            
            while low <= high {
                let mid = (low + high) / 2
                let range = ranges[mid]
                
                if NSLocationInRange(location, range) {
                    return mid
                } else if location < range.location {
                    high = mid - 1
                } else {
                    low = mid + 1
                }
            }
            return nil
        }
        
        func restoreScrollPosition(to paragraphIndex: Int, in textView: UITextView) {
            guard paragraphIndex < parent.paragraphRanges.count else { return }
            let range = parent.paragraphRanges[paragraphIndex]
            
            guard range.location < textView.attributedText.length else { return }
            
            guard let layoutManager = textView.textLayoutManager,
                  let storage = layoutManager.textContentManager as? NSTextContentStorage else {
                return
            }
            
            let documentStart = storage.documentRange.location
            guard let targetLocation = storage.location(documentStart, offsetBy: range.location) else {
                return
            }
            
            var targetRect: CGRect? = nil
            layoutManager.enumerateTextLayoutFragments(
                from: targetLocation,
                options: [.ensuresLayout]
            ) { fragment in
                targetRect = fragment.layoutFragmentFrame
                return false
            }
            
            if let rect = targetRect {
                let targetY = max(0, rect.origin.y + textView.textContainerInset.top - 20) // 20pt padding
                let maxY = max(0, textView.contentSize.height - textView.bounds.height)
                let clampedY = min(targetY, maxY)
                
                textView.setContentOffset(CGPoint(x: 0, y: clampedY), animated: false)
            }
        }
    }
}

class ReaderUITextView: UITextView {
    var onCustomTranslate: ((String) -> Void)?
    var onAddToGlossary: ((String) -> Void)?
    
    private var rippleLayer: CAShapeLayer?
    
    override func buildMenu(with builder: UIMenuBuilder) {
        // Remove standard "Translate" action to block Apple's translation
        builder.remove(menu: .lookup)
        
        // Add our custom "AI Translate" action
        let translateAction = UIAction(
            title: "🔮 AI-перевод",
            image: UIImage(systemName: "sparkles")
        ) { [weak self] action in
            guard let self = self,
                  let range = self.selectedTextRange,
                  let text = self.text(in: range),
                  !text.isEmpty else { return }
            
            self.onCustomTranslate?(text)
        }
        
        // Add "Add to Glossary" action
        let glossaryAction = UIAction(
            title: "📖 В глоссарий",
            image: UIImage(systemName: "book.closed")
        ) { [weak self] action in
            guard let self = self,
                  let range = self.selectedTextRange,
                  let text = self.text(in: range),
                  !text.isEmpty else { return }
            
            self.onAddToGlossary?(text)
        }
        
        let menu = UIMenu(options: .displayInline, children: [translateAction, glossaryAction])
        builder.insertChild(menu, atStartOfMenu: .root) 
        
        super.buildMenu(with: builder)
    }
    
    // Ripple effect for visual feedback
    func showRipple(at point: CGPoint) {
        // Remove any existing ripple
        rippleLayer?.removeFromSuperlayer()
        
        let ripple = CAShapeLayer()
        let initialSize: CGFloat = 20
        let initialRect = CGRect(
            x: point.x - initialSize / 2,
            y: point.y - initialSize / 2,
            width: initialSize,
            height: initialSize
        )
        
        ripple.path = UIBezierPath(ovalIn: initialRect).cgPath
        ripple.fillColor = tintColor.withAlphaComponent(0.15).cgColor
        ripple.opacity = 1.0
        
        layer.addSublayer(ripple)
        rippleLayer = ripple
        
        // Animate expansion and fade
        let finalSize: CGFloat = 100
        let finalRect = CGRect(
            x: point.x - finalSize / 2,
            y: point.y - finalSize / 2,
            width: finalSize,
            height: finalSize
        )
        
        let pathAnimation = CABasicAnimation(keyPath: "path")
        pathAnimation.toValue = UIBezierPath(ovalIn: finalRect).cgPath
        pathAnimation.duration = 0.4
        pathAnimation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        
        let opacityAnimation = CABasicAnimation(keyPath: "opacity")
        opacityAnimation.toValue = 0
        opacityAnimation.duration = 0.4
        opacityAnimation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        
        let group = CAAnimationGroup()
        group.animations = [pathAnimation, opacityAnimation]
        group.duration = 0.4
        group.isRemovedOnCompletion = true
        
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            self?.rippleLayer?.removeFromSuperlayer()
            self?.rippleLayer = nil
        }
        ripple.add(group, forKey: "ripple")
        CATransaction.commit()
    }
    
    // For older iOS versions or valid action checking
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        // Explicitly block known translation selectors if needed
        let selectorString = NSStringFromSelector(action)
        if selectorString.contains("translate") {
            return false
        }
        return super.canPerformAction(action, withSender: sender)
    }
}

