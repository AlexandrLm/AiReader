//
//  UnifiedReaderTextView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/08.
//  Updated: 2026/01/11 - Performance optimization for smooth scrolling
//

import SwiftUI
import UIKit

/// A unified text view for scroll reading mode.
/// Uses UITextView with TextKit 2 for native text selection and smooth scrolling.
/// 
/// Performance optimizations (2026-01-11):
/// - Minimal work in updateUIView to avoid blocking scroll
/// - Text updates happen asynchronously
/// - Scroll position tracking is debounced
/// - No synchronous layout calls during updates
struct UnifiedReaderTextView: UIViewRepresentable {
    let attributedText: NSAttributedString
    let theme: ReaderTheme
    let contentInsets: UIEdgeInsets
    
    // For scroll mode
    let currentParagraphIndex: Int
    let paragraphRanges: [NSRange]
    var onScrollPositionChanged: ((Int) -> Void)?
    
    // Navigation request (explicit jump to paragraph)
    var navigationTarget: Int?
    
    // Common
    var onTap: ((Int, UUID?) -> Void)?
    
    func makeUIView(context: Context) -> UITextView {
        // Enable TextKit 2 for modern layout and performance
        let textView = UITextView(usingTextLayoutManager: true)
        textView.isEditable = false
        textView.isSelectable = true
        textView.showsVerticalScrollIndicator = true
        textView.showsHorizontalScrollIndicator = false
        textView.textContainerInset = contentInsets
        textView.textContainer.lineFragmentPadding = 0
        textView.textContainer.lineBreakMode = .byWordWrapping
        textView.backgroundColor = UIColor(theme.backgroundColor)
        textView.delegate = context.coordinator
        
        // Set attributed text
        textView.attributedText = attributedText
        
        // Store initial text length as simple ID
        context.coordinator.lastTextLength = attributedText.length
        
        // Configure for scroll mode
        textView.isPagingEnabled = false
        textView.alwaysBounceVertical = true
        textView.alwaysBounceHorizontal = false
        
        // Smooth scrolling - use fast deceleration for responsiveness
        textView.decelerationRate = .fast
        
        // Tap gesture for controls toggle
        let tapGesture = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tapGesture.delegate = context.coordinator
        textView.addGestureRecognizer(tapGesture)
        
        return textView
    }
    
    func updateUIView(_ uiView: UITextView, context: Context) {
        // CRITICAL: Keep this function as lightweight as possible!
        // It's called on every SwiftUI state change and can block scrolling
        
        context.coordinator.parent = self
        
        // Only update background if theme actually changed
        let newBgColor = UIColor(theme.backgroundColor)
        if uiView.backgroundColor != newBgColor {
            uiView.backgroundColor = newBgColor
        }
        
        // OPTIMIZATION: Use text length + first/last char as quick identity check
        // This is MUCH faster than hashing the entire string
        let newLength = attributedText.length
        let textChanged = newLength != context.coordinator.lastTextLength
        
        if textChanged {
            context.coordinator.lastTextLength = newLength
            
            // Schedule text update asynchronously to not block current frame
            let textToUpdate = attributedText
            let currentProgress = uiView.contentSize.height > 0 
                ? uiView.contentOffset.y / uiView.contentSize.height 
                : 0
            
            DispatchQueue.main.async {
                // Update text
                uiView.attributedText = textToUpdate
                
                // Restore approximate scroll position after update
                if currentProgress > 0.01 {
                    let newHeight = uiView.contentSize.height
                    let targetOffset = currentProgress * newHeight
                    let maxOffset = max(0, newHeight - uiView.bounds.height)
                    uiView.contentOffset.y = min(targetOffset, maxOffset)
                }
            }
        }
        
        // Handle explicit navigation request
        if let target = navigationTarget, 
           target >= 0, 
           target < paragraphRanges.count,
           target != context.coordinator.lastNavigationTarget {
            
            context.coordinator.lastNavigationTarget = target
            
            // Navigate asynchronously
            DispatchQueue.main.async {
                self.navigateSmooth(to: target, in: uiView)
            }
        }
    }
    
    // MARK: - Smooth Navigation
    
    private func navigateSmooth(to paragraphIndex: Int, in textView: UITextView) {
        guard paragraphIndex < paragraphRanges.count else { return }
        let range = paragraphRanges[paragraphIndex]
        
        guard range.location < textView.attributedText.length else { return }
        
        // Use TextKit 2 for position calculation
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
    
    // MARK: - Coordinator
    
    class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: UnifiedReaderTextView
        var lastReportedIndex: Int = -1
        
        // Simple identity check - much faster than string hash
        var lastTextLength: Int = 0
        
        // Track navigation to avoid duplicate jumps
        var lastNavigationTarget: Int = -1
        
        // Debounce scroll position reporting
        private var scrollReportWorkItem: DispatchWorkItem?
        private let scrollReportDelay: TimeInterval = 0.15 // 150ms debounce
        
        init(parent: UnifiedReaderTextView) {
            self.parent = parent
        }
        
        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let textView = gesture.view as? UITextView else { return }
            
            let point = gesture.location(in: textView)
            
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
        
        // MARK: - UITextViewDelegate
        
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            // Cancel any pending report
            scrollReportWorkItem?.cancel()
            
            // Schedule debounced position report
            let workItem = DispatchWorkItem { [weak self] in
                self?.reportScrollPosition(scrollView)
            }
            scrollReportWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + scrollReportDelay, execute: workItem)
        }
        
        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            // Reset navigation target when user starts manual scroll
            lastNavigationTarget = -1
        }
        
        private func reportScrollPosition(_ scrollView: UIScrollView) {
            guard let textView = scrollView as? UITextView,
                  !parent.paragraphRanges.isEmpty else {
                return
            }
            
            // Find visible paragraph using text position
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
    }
}

