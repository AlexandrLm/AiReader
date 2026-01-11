//
//  UnifiedReaderTextView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/08.
//  Updated: 2026/01/11 - Fixed scroll jerking issues
//

import SwiftUI
import UIKit

/// A unified text view for both paged and scroll reading modes.
/// Uses UITextView for native text selection/copy and consistent rendering.
/// 
/// Improvements (2026-01-11):
/// - Throttled scroll updates to prevent excessive callbacks
/// - Smart height compensation to prevent scroll jumps during text updates
/// - Animated navigation for smooth user experience
/// - Separated text update from navigation logic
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
        
        // Store initial text hash
        context.coordinator.lastTextHash = attributedText.string.hashValue
        
        // Configure for scroll mode
        textView.isPagingEnabled = false
        textView.alwaysBounceVertical = true
        textView.alwaysBounceHorizontal = false
        
        // Smooth scrolling
        textView.decelerationRate = .normal
        
        // Tap gesture for controls toggle
        let tapGesture = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tapGesture.delegate = context.coordinator
        textView.addGestureRecognizer(tapGesture)
        
        return textView
    }
    
    func updateUIView(_ uiView: UITextView, context: Context) {
        context.coordinator.parent = self
        
        // Update appearance
        uiView.backgroundColor = UIColor(theme.backgroundColor)
        
        // OPTIMIZATION: Check if text actually changed using hash
        let newTextHash = attributedText.string.hashValue
        let textChanged = newTextHash != context.coordinator.lastTextHash
        
        if textChanged {
            // Save current scroll state BEFORE updating text
            let currentOffset = uiView.contentOffset
            let currentHeight = uiView.contentSize.height
            let wasAtTop = currentOffset.y < 50
            let progressRatio = currentHeight > 0 ? currentOffset.y / currentHeight : 0
            
            // Update text through textStorage for smoother update
            // This avoids full layout recalculation that attributedText assignment causes
            let textStorage = uiView.textStorage
            textStorage.beginEditing()
            textStorage.setAttributedString(attributedText)
            textStorage.endEditing()
            
            context.coordinator.lastTextHash = newTextHash
            
            // SMART HEIGHT COMPENSATION: Maintain relative position after text update
            // Only if we weren't at the top and there's no pending navigation
            if !wasAtTop && navigationTarget == nil {
                // Allow layout to complete
                uiView.layoutIfNeeded()
                
                let newHeight = uiView.contentSize.height
                if newHeight > 0 && currentHeight > 0 {
                    // Proportionally restore position based on document progress
                    let newOffset = progressRatio * newHeight
                    let maxOffset = max(0, newHeight - uiView.bounds.height)
                    let clampedOffset = min(newOffset, maxOffset)
                    
                    // Apply silently without triggering scroll callbacks
                    context.coordinator.isSilentScroll = true
                    uiView.contentOffset.y = clampedOffset
                    context.coordinator.isSilentScroll = false
                }
            }
        }
        
        // Handle explicit navigation request (e.g., from TOC, chapter jump)
        if let target = navigationTarget, target >= 0, target < paragraphRanges.count {
            // Only navigate if this is a new request
            if target != context.coordinator.lastNavigationTarget {
                context.coordinator.lastNavigationTarget = target
                navigateSmooth(to: target, in: uiView, animated: true)
            }
        }
    }
    
    // MARK: - Smooth Navigation
    
    /// Navigates to a paragraph with smooth animation
    private func navigateSmooth(to paragraphIndex: Int, in textView: UITextView, animated: Bool) {
        guard paragraphIndex < paragraphRanges.count else { return }
        let range = paragraphRanges[paragraphIndex]
        
        guard range.location < textView.attributedText.length else { return }
        
        // Use TextKit 2 for accurate position calculation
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
            options: [.ensuresLayout, .ensuresExtraLineFragment]
        ) { fragment in
            targetRect = fragment.layoutFragmentFrame
            return false // Stop after first fragment
        }
        
        if let rect = targetRect {
            let targetY = max(0, rect.origin.y + textView.textContainerInset.top - 20)
            let maxY = max(0, textView.contentSize.height - textView.bounds.height)
            let clampedY = min(targetY, maxY)
            
            if animated {
                // Smooth animated scroll
                UIView.animate(
                    withDuration: 0.3,
                    delay: 0,
                    options: [.curveEaseInOut, .allowUserInteraction]
                ) {
                    textView.contentOffset = CGPoint(x: 0, y: clampedY)
                }
            } else {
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
        
        // OPTIMIZATION: Throttle scroll updates
        private var lastScrollUpdateTime: Date = Date.distantPast
        private let scrollThrottleInterval: TimeInterval = 0.1 // Max 10 updates/sec
        
        // OPTIMIZATION: Track text changes by hash instead of full comparison
        var lastTextHash: Int = 0
        
        // Track navigation to avoid duplicate jumps
        var lastNavigationTarget: Int = -1
        
        // Flag to prevent scroll callbacks during programmatic scrolling
        var isSilentScroll = false
        
        init(parent: UnifiedReaderTextView) {
            self.parent = parent
        }
        
        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let textView = gesture.view as? UITextView else { return }
            
            let point = gesture.location(in: textView)
            
            // Get character index at tap point using text position
            if let tapPosition = textView.closestPosition(to: point),
               let range = textView.tokenizer.rangeEnclosingPosition(
                   tapPosition,
                   with: .character,
                   inDirection: UITextDirection(rawValue: UITextLayoutDirection.right.rawValue)
               ) {
                let location = textView.offset(from: textView.beginningOfDocument, to: range.start)
                
                // Get paragraph ID from attributes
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
        
        // Allow tap gesture to work alongside text selection
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            return true
        }
        
        // MARK: - UITextViewDelegate
        
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            // Skip if this is a programmatic scroll
            guard !isSilentScroll else { return }
            
            // THROTTLE: Limit scroll callbacks to reduce CPU usage
            let now = Date()
            guard now.timeIntervalSince(lastScrollUpdateTime) >= scrollThrottleInterval else {
                return
            }
            lastScrollUpdateTime = now
            
            // Detect visible paragraph using binary search
            guard let textView = scrollView as? UITextView,
                  !parent.paragraphRanges.isEmpty else {
                return
            }
            
            // Check point slightly below top inset for better accuracy
            let searchY = scrollView.contentOffset.y + parent.contentInsets.top + 30
            let searchPoint = CGPoint(x: 20, y: searchY)
            
            if let tapPosition = textView.closestPosition(to: searchPoint) {
                let location = textView.offset(from: textView.beginningOfDocument, to: tapPosition)
                
                if let index = binarySearchRange(containing: location, in: parent.paragraphRanges) {
                    // Only report if changed and different from last
                    if index != parent.currentParagraphIndex && index != lastReportedIndex {
                        lastReportedIndex = index
                        // Use async to avoid blocking scroll
                        DispatchQueue.main.async { [weak self] in
                            self?.parent.onScrollPositionChanged?(index)
                        }
                    }
                }
            }
        }
        
        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            // Reset navigation target when user starts scrolling manually
            lastNavigationTarget = -1
        }
        
        // MARK: - Binary Search
        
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
