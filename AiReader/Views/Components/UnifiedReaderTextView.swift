import SwiftUI
import UIKit
import Combine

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
    let updateVersion: Int
    var onScrollPositionChanged: ((Int) -> Void)?
    var navigationTarget: Int?
    var onTap: ((Int, UUID?, Bool) -> Void)? // location, paragraphId, isCenterTap
    var onTapFootnote: ((String) -> Void)?
    var onAddToGlossary: ((String) -> Void)?
    var onTranslateSelection: ((String) -> Void)?
    var onShareQuote: ((String) -> Void)?
    var onHighlightSelection: ((String, AnnotationColor, UUID, Int, Int) -> Void)?
    var onAddNote: ((String, UUID, Int, Int) -> Void)?
    var onHoldParagraph: ((UUID) -> Void)?
    var onReleaseParagraph: (() -> Void)?
    
    func makeUIView(context: Context) -> ReaderUITextView {
        let textView = ReaderUITextView(usingTextLayoutManager: true)
        textView.isHidden = false // Ensure visibility
        textView.isEditable = false
        textView.isSelectable = true
        textView.showsVerticalScrollIndicator = false
        textView.showsHorizontalScrollIndicator = false
        textView.textContainerInset = contentInsets
        textView.textContainer.lineFragmentPadding = 0
        textView.textContainer.lineBreakMode = .byWordWrapping
        textView.backgroundColor = UIColor(theme.backgroundColor)
        textView.delegate = context.coordinator
        textView.attributedText = attributedText
        
        context.coordinator.lastTextLength = attributedText.length
        context.coordinator.lastUpdateVersion = updateVersion
        
        textView.isPagingEnabled = false
        textView.alwaysBounceVertical = true
        textView.alwaysBounceHorizontal = false
        textView.decelerationRate = .normal
        
        // Custom Interaction
        textView.onCustomTranslate = { text in
             context.coordinator.parent.onTranslateSelection?(text)
        }
        
        textView.onAddToGlossary = { text in
            context.coordinator.parent.onAddToGlossary?(text)
        }
        
        textView.onShareQuote = { text in
            context.coordinator.parent.onShareQuote?(text)
        }
        
        textView.onHighlightSelection = { text, color, paraId, loc, len in
            context.coordinator.parent.onHighlightSelection?(text, color, paraId, loc, len)
        }
        
        textView.onAddNote = { text, paraId, loc, len in
            context.coordinator.parent.onAddNote?(text, paraId, loc, len)
        }
        
        let tapGesture = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tapGesture.delegate = context.coordinator
        textView.addGestureRecognizer(tapGesture)
        
        let longPress = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleLongPress(_:)))
        longPress.minimumPressDuration = 0.35 // Slightly longer than tap but responsive
        textView.addGestureRecognizer(longPress)
        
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
        // Check if text object changed (new instance), length changed, or update version changed
        let textChanged = attributedText !== context.coordinator.lastAttributedText || 
                          newLength != context.coordinator.lastTextLength ||
                          updateVersion != context.coordinator.lastUpdateVersion
        
        if textChanged {
            context.coordinator.lastAttributedText = attributedText
            context.coordinator.lastTextLength = newLength
            context.coordinator.lastUpdateVersion = updateVersion
            
            let textToUpdate = attributedText
            
            // Capture current scroll proportion before update
            let oldOffset = uiView.contentOffset.y
            let oldHeight = uiView.contentSize.height
            let scrollProportion = oldHeight > 0 ? oldOffset / oldHeight : 0
            
            // Suppress implicit animations during text replacement
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            
            context.coordinator.isRestoringPosition = true
            uiView.attributedText = textToUpdate
            
            // Restore scroll position using proportion as fast initial estimate
            if oldHeight > 0 && uiView.contentSize.height > 0 {
                let estimatedOffset = scrollProportion * uiView.contentSize.height
                uiView.contentOffset = CGPoint(x: 0, y: max(0, estimatedOffset))
            }
            
            // Then refine position using paragraph-based anchor
            if context.coordinator.parent.currentParagraphIndex >= 0 {
                context.coordinator.restoreScrollPosition(to: context.coordinator.parent.currentParagraphIndex, in: uiView)
            }
            
            CATransaction.commit()
            
            // Delay clearing the flag to prevent scroll callbacks from firing during layout
            DispatchQueue.main.async {
                context.coordinator.isRestoringPosition = false
            }
        }
        
        if let target = navigationTarget, 
           target >= 0, 
           target < paragraphRanges.count,
           target != context.coordinator.lastNavigationTarget {
            
            context.coordinator.lastNavigationTarget = target
            DispatchQueue.main.async {
                context.coordinator.navigateTo(paragraphIndex: target, in: uiView, animated: true)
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
        var lastUpdateVersion: Int = 0
        weak var lastAttributedText: NSAttributedString?
        var lastNavigationTarget: Int = -1
        var isRestoringPosition: Bool = false
        
        private var scrollSubject = PassthroughSubject<UIScrollView, Never>()
        private var cancellables = Set<AnyCancellable>()
        
        init(parent: UnifiedReaderTextView) {
            self.parent = parent
            super.init()
            setupDebounce()
        }
        
        private func setupDebounce() {
            scrollSubject
                .debounce(for: .seconds(0.15), scheduler: RunLoop.main)
                .sink { [weak self] scrollView in
                    self?.reportScrollPosition(scrollView)
                }
                .store(in: &cancellables)
        }
        
        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let textView = gesture.view as? ReaderUITextView else { return }
            
            // Prevent accidental taps while scrolling
            if textView.isDragging || textView.isDecelerating {
                return
            }
            
            let point = gesture.location(in: textView)
            
            // Check if tap was in the center area (middle 60% of the screen horizontally)
            let width = textView.bounds.width
            let isCenterTap = point.x > width * 0.2 && point.x < width * 0.8
            
            if let tapPosition = textView.closestPosition(to: point),
               let range = textView.tokenizer.rangeEnclosingPosition(
                   tapPosition,
                   with: .character,
                   inDirection: UITextDirection(rawValue: UITextLayoutDirection.right.rawValue)
               ) {
                let location = textView.offset(from: textView.beginningOfDocument, to: range.start)
                
                if location < textView.attributedText.length {
                    // Check for footnote
                    if let footnoteId = textView.attributedText.attribute(.footnoteId, at: location, effectiveRange: nil) as? String {
                        parent.onTapFootnote?(footnoteId)
                        return
                    }
                    
                    // Check for paragraph ID
                    let paragraphId = textView.attributedText.attribute(
                        .paragraphId,
                        at: location,
                        effectiveRange: nil
                    ) as? UUID
                    
                    parent.onTap?(location, paragraphId, isCenterTap)
                } else {
                    parent.onTap?(-1, nil, isCenterTap)
                }
            } else {
                parent.onTap?(-1, nil, isCenterTap)
            }
        }
        
        @objc func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
            guard let textView = gesture.view as? ReaderUITextView else { return }
            
            let point = gesture.location(in: textView)
            
            if gesture.state == .began {
                if let tapPosition = textView.closestPosition(to: point) {
                    let location = textView.offset(from: textView.beginningOfDocument, to: tapPosition)
                    
                    if location < textView.attributedText.length {
                        if let paragraphId = textView.attributedText.attribute(
                            .paragraphId,
                            at: location,
                            effectiveRange: nil
                        ) as? UUID {
                            parent.onHoldParagraph?(paragraphId)
                        }
                    }
                }
            } else if gesture.state == .ended || gesture.state == .cancelled || gesture.state == .failed {
                parent.onReleaseParagraph?()
            }
        }
        
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            return true
        }
        
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            // Prevent layout shifts or programmatic scrolling from overwriting the reading progress
            guard !isRestoringPosition,
                  scrollView.isTracking || scrollView.isDragging || scrollView.isDecelerating else {
                return
            }
            
            scrollSubject.send(scrollView)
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
            navigateTo(paragraphIndex: paragraphIndex, in: textView, animated: false)
        }
        
        func navigateTo(paragraphIndex: Int, in textView: UITextView, animated: Bool) {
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
            
            scrollToEstimatedTarget(targetLocation: targetLocation, in: textView, animated: animated, attempt: 0)
        }
        
        private func scrollToEstimatedTarget(targetLocation: NSTextLocation, in textView: UITextView, animated: Bool, attempt: Int) {
            guard attempt < 3 else { return } // Prevent infinite loops
            guard let layoutManager = textView.textLayoutManager else { return }
            
            var targetRect: CGRect? = nil
            layoutManager.enumerateTextLayoutFragments(from: targetLocation, options: [.ensuresLayout]) { fragment in
                targetRect = fragment.layoutFragmentFrame
                return false
            }
            
            guard let rect = targetRect else { return }
            
            // Mathematically anchor at origin.y so it appears seamlessly at the textContainer padding depth.
            let targetY = max(0, rect.origin.y)
            let neededHeight = targetY + textView.bounds.height
            
            let applyOffset = {
                if textView.contentSize.height < neededHeight {
                    textView.contentSize = CGSize(width: textView.contentSize.width, height: neededHeight + 500)
                }
                textView.contentOffset = CGPoint(x: 0, y: targetY)
            }
            
            // Step 1: Jump to the currently estimated target map.
            if animated {
                UIView.animate(withDuration: attempt == 0 ? 0.25 : 0.15, delay: 0, options: [.curveEaseOut]) {
                    applyOffset()
                } completion: { _ in
                    self.verifyScrollPosition(targetLocation: targetLocation, currentTargetY: targetY, in: textView, animated: animated, attempt: attempt)
                }
            } else {
                applyOffset()
                // Yield to main unblock Layout updates
                DispatchQueue.main.async {
                    self.verifyScrollPosition(targetLocation: targetLocation, currentTargetY: targetY, in: textView, animated: animated, attempt: attempt)
                }
            }
        }
        
        private func verifyScrollPosition(targetLocation: NSTextLocation, currentTargetY: CGFloat, in textView: UITextView, animated: Bool, attempt: Int) {
            guard let layoutManager = textView.textLayoutManager else { return }
            
            var targetRect: CGRect? = nil
            // Because the text is now visibly rendered on screen, layoutManager has updated the physical locations of everything!
            layoutManager.enumerateTextLayoutFragments(from: targetLocation, options: [.ensuresLayout]) { fragment in
                targetRect = fragment.layoutFragmentFrame
                return false
            }
            
            guard let rect = targetRect else { return }
            
            let updatedTargetY = max(0, rect.origin.y)
            
            // Step 2: Did the true physical document coordinate shift by more than 5pt from where we just animated?
            // If so, the layout engine tricked us originally. We recalculate and snap to the mathematically perfect destination iteratively.
            if abs(updatedTargetY - currentTargetY) > 5 {
                self.scrollToEstimatedTarget(targetLocation: targetLocation, in: textView, animated: animated, attempt: attempt + 1)
            }
        }
    }
}

class ReaderUITextView: UITextView {
    var onCustomTranslate: ((String) -> Void)?
    var onAddToGlossary: ((String) -> Void)?
    var onShareQuote: ((String) -> Void)?
    var onHighlightSelection: ((String, AnnotationColor, UUID, Int, Int) -> Void)?
    var onAddNote: ((String, UUID, Int, Int) -> Void)?
    
    override func buildMenu(with builder: UIMenuBuilder) {
        // Remove standard "Translate" action to block Apple's translation
        builder.remove(menu: .lookup)
        
        // Add our custom "AI Translate" action
        let translateAction = UIAction(
            title: "AI-перевод",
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
            title: "В глоссарий",
            image: UIImage(systemName: "book.closed")
        ) { [weak self] action in
            guard let self = self,
                  let range = self.selectedTextRange,
                  let text = self.text(in: range),
                  !text.isEmpty else { return }
            
            self.onAddToGlossary?(text)
        }
        
        // Add "Create Quote Card" action
        let quoteAction = UIAction(
            title: "Цитата",
            image: UIImage(systemName: "quote.bubble")
        ) { [weak self] action in
            guard let self = self,
                  let range = self.selectedTextRange,
                  let text = self.text(in: range),
                  !text.isEmpty else { return }
            
            self.onShareQuote?(text)
        }
        
        let menu = UIMenu(options: .displayInline, children: [translateAction, glossaryAction, quoteAction])
        builder.insertChild(menu, atStartOfMenu: .root)
        
        // Add Annotation Actions
        let highlightColors: [(AnnotationColor, String)] = [
            (.yellow, "Жёлтый"),
            (.green, "Зелёный"),
            (.blue, "Синий"),
            (.pink, "Розовый"),
            (.purple, "Фиолетовый")
        ]
        
        let colorActions = highlightColors.map { color, name in
            UIAction(
                title: name,
                image: UIImage(systemName: "circle.fill")?.withTintColor(UIColor(color.color), renderingMode: .alwaysOriginal)
            ) { [weak self] _ in
                guard let self = self,
                      let range = self.selectedTextRange,
                      let text = self.text(in: range),
                      !text.isEmpty else { return }
                
                let info = self.extractParagraphInfo()
                guard let paraId = info.paragraphId else { return }
                self.onHighlightSelection?(text, color, paraId, info.offsetInParagraph, info.length)
            }
        }
        
        let highlightMenu = UIMenu(
            title: "Выделить",
            image: UIImage(systemName: "highlighter"),
            children: colorActions
        )
        
        let noteAction = UIAction(
            title: "Заметка",
            image: UIImage(systemName: "note.text")
        ) { [weak self] _ in
            guard let self = self,
                  let range = self.selectedTextRange,
                  let text = self.text(in: range),
                  !text.isEmpty else { return }
            
            let info = self.extractParagraphInfo()
            guard let paraId = info.paragraphId else { return }
            self.onAddNote?(text, paraId, info.offsetInParagraph, info.length)
        }
        
        let annotationMenu = UIMenu(options: .displayInline, children: [highlightMenu, noteAction])
        builder.insertChild(annotationMenu, atStartOfMenu: .root)
        
        super.buildMenu(with: builder)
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
    // MARK: - Annotation Helpers
    
    /// Extract paragraph ID and offset within that paragraph from the current selection.
    private func extractParagraphInfo() -> (paragraphId: UUID?, offsetInParagraph: Int, length: Int) {
        let nsRange = self.selectedRange
        guard nsRange.length > 0,
              let attrText = self.textStorage as? NSTextStorage ?? (self.attributedText as? NSTextStorage) else {
            // Fallback: try to get from attributedText directly
            return extractFromAttributedText(nsRange: nsRange)
        }
        return extractFromStorage(attrText, nsRange: nsRange)
    }
    
    private func extractFromAttributedText(nsRange: NSRange) -> (paragraphId: UUID?, offsetInParagraph: Int, length: Int) {
        let attrText = self.attributedText ?? NSAttributedString()
        let fullLength = attrText.length
        guard nsRange.location < fullLength else {
            return (nil, 0, nsRange.length)
        }
        
        // Find paragraphId at selection start
        var effectiveRange = NSRange()
        guard let paragraphId = attrText.attribute(.paragraphId, at: nsRange.location, longestEffectiveRange: &effectiveRange, in: NSRange(location: 0, length: fullLength)) as? UUID else {
            return (nil, 0, nsRange.length)
        }
        
        let offsetInParagraph = nsRange.location - effectiveRange.location
        return (paragraphId, offsetInParagraph, nsRange.length)
    }
    
    private func extractFromStorage(_ storage: NSTextStorage, nsRange: NSRange) -> (paragraphId: UUID?, offsetInParagraph: Int, length: Int) {
        let fullLength = storage.length
        guard nsRange.location < fullLength else {
            return (nil, 0, nsRange.length)
        }
        
        var effectiveRange = NSRange()
        guard let paragraphId = storage.attribute(.paragraphId, at: nsRange.location, longestEffectiveRange: &effectiveRange, in: NSRange(location: 0, length: fullLength)) as? UUID else {
            return (nil, 0, nsRange.length)
        }
        
        let offsetInParagraph = nsRange.location - effectiveRange.location
        return (paragraphId, offsetInParagraph, nsRange.length)
    }
}
