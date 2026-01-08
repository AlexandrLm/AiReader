//
//  UnifiedReaderTextView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/08.
//

import SwiftUI
import UIKit

/// A unified text view for both paged and scroll reading modes.
/// Uses UITextView for native text selection/copy and consistent rendering.
struct UnifiedReaderTextView: UIViewRepresentable {
    let attributedText: NSAttributedString
    let theme: ReaderTheme
    let isPagedMode: Bool
    let contentInsets: UIEdgeInsets
    
    // For paged mode
    let pageSize: CGSize
    @Binding var currentPageIndex: Int
    let totalPages: Int
    
    // For scroll mode
    let currentParagraphIndex: Int
    let paragraphRanges: [NSRange]
    var onScrollPositionChanged: ((Int) -> Void)?
    
    // Common
    var onTap: ((Int, UUID?) -> Void)?
    
    func makeUIView(context: Context) -> UITextView {
        // Explicitly opt-out of TextKit 2 to avoid compatibility warnings when using layoutManager
        let textView = UITextView(usingTextLayoutManager: false)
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
        
        // Configure for mode
        if isPagedMode {
            textView.isPagingEnabled = true
            textView.alwaysBounceHorizontal = true
            textView.alwaysBounceVertical = false
        } else {
            textView.isPagingEnabled = false
            textView.alwaysBounceVertical = true
            textView.alwaysBounceHorizontal = false
        }
        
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
        
        // Update text if content changed
        if uiView.attributedText != attributedText {
            uiView.attributedText = attributedText
            
            // Restore position based on currentParagraphIndex (Anchor Paragraph Strategy)
            if !isPagedMode && !paragraphRanges.isEmpty && currentParagraphIndex < paragraphRanges.count {
                let range = paragraphRanges[currentParagraphIndex]
                if range.location < uiView.attributedText.length {
                    
                    // Force layout to ensure we can get the rect
                    uiView.layoutManager.ensureLayout(for: uiView.textContainer)
                    
                    let glyphRange = uiView.layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
                    var rect = uiView.layoutManager.boundingRect(forGlyphRange: glyphRange, in: uiView.textContainer)
                    
                    // Adjust for insets
                    rect.origin.y += uiView.textContainerInset.top
                    rect.origin.x += uiView.textContainerInset.left
                    
                    // We want to scroll so that this rect is at the top (minus some padding)
                    // The textContainerInset.top already provides some padding from the view edge.
                    let targetOffsetY = max(0, rect.origin.y - uiView.textContainerInset.top)
                    
                    // Clamp to valid scroll range
                    let maxOffsetY = max(0, uiView.contentSize.height - uiView.bounds.height)
                    
                    uiView.setContentOffset(CGPoint(x: 0, y: min(targetOffsetY, maxOffsetY)), animated: false)
                }
            }
        }
        
        // Handle paged mode navigation
        if isPagedMode && totalPages > 0 {
            let targetOffset = CGFloat(currentPageIndex) * pageSize.width
            if abs(uiView.contentOffset.x - targetOffset) > 1 {
                uiView.setContentOffset(CGPoint(x: targetOffset, y: 0), animated: false)
            }
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }
    
    // MARK: - Coordinator
    
    class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: UnifiedReaderTextView
        
        init(parent: UnifiedReaderTextView) {
            self.parent = parent
        }
        
        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let textView = gesture.view as? UITextView else { return }
            
            let point = gesture.location(in: textView)
            
            // Get character index at tap point using text position
            if let tapPosition = textView.closestPosition(to: point),
               let range = textView.tokenizer.rangeEnclosingPosition(tapPosition, with: .character, inDirection: UITextDirection(rawValue: UITextLayoutDirection.right.rawValue)) {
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
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            return true
        }
        
        // MARK: - UITextViewDelegate
        
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            if parent.isPagedMode {
                // Calculate current page from offset
                let pageWidth = parent.pageSize.width
                if pageWidth > 0 {
                    let pageIndex = Int(round(scrollView.contentOffset.x / pageWidth))
                    let clampedIndex = max(0, min(pageIndex, parent.totalPages - 1))
                    
                    if clampedIndex != parent.currentPageIndex {
                        DispatchQueue.main.async {
                            self.parent.currentPageIndex = clampedIndex
                        }
                    }
                }
            } else {
                // For scroll mode, detect visible paragraph with Binary Search
                guard let textView = scrollView as? UITextView, !parent.paragraphRanges.isEmpty else { return }
                
                // Check point slightly below top inset
                let searchY = scrollView.contentOffset.y + parent.contentInsets.top + 30
                let searchPoint = CGPoint(x: 20, y: searchY)
                
                if let tapPosition = textView.closestPosition(to: searchPoint) {
                    let location = textView.offset(from: textView.beginningOfDocument, to: tapPosition)
                    
                    if let index = binarySearchRange(containing: location, in: parent.paragraphRanges) {
                        if index != parent.currentParagraphIndex {
                            // Debounce or directly report? Direct for now, parent handles logic
                            DispatchQueue.main.async {
                                self.parent.onScrollPositionChanged?(index)
                            }
                        }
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
        
        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            if parent.isPagedMode {
                let pageWidth = parent.pageSize.width
                if pageWidth > 0 {
                    let pageIndex = Int(round(scrollView.contentOffset.x / pageWidth))
                    let clampedIndex = max(0, min(pageIndex, parent.totalPages - 1))
                    DispatchQueue.main.async {
                        self.parent.currentPageIndex = clampedIndex
                    }
                }
            }
        }
    }
}
