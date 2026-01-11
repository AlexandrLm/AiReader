//
//  PageViewController.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/06.
//  Updated: 2026/01/11 - Fixed page flipping issues
//

import SwiftUI
import UIKit

/// A UIViewControllerRepresentable that wraps UIPageViewController for book-like page turning.
/// 
/// Improvements (2026-01-11):
/// - Fixed issue where pages would appear to flip backwards while content moves forward
/// - Added proper user swipe tracking to distinguish user gestures from programmatic navigation
/// - Removed version UUID checking that was causing unnecessary page reloads
/// - Added page view controller caching for smoother performance
/// - Added haptic feedback on page turns
struct PageViewController: UIViewControllerRepresentable {
    var pages: [RenderPage]
    @Binding var currentPageIndex: Int
    
    // Config needed for the child views
    let theme: ReaderTheme
    
    // Action
    var onTap: ((Int, UUID?) -> Void)?
    
    func makeUIViewController(context: Context) -> UIPageViewController {
        let pageViewController = UIPageViewController(
            transitionStyle: .pageCurl,
            navigationOrientation: .horizontal,
            options: [.spineLocation: NSNumber(value: UIPageViewController.SpineLocation.min.rawValue)]
        )
        pageViewController.dataSource = context.coordinator
        pageViewController.delegate = context.coordinator
        
        // Initial Page
        if !pages.isEmpty, currentPageIndex < pages.count {
            let initialVC = context.coordinator.viewController(for: currentPageIndex)
            pageViewController.setViewControllers([initialVC], direction: .forward, animated: false)
            context.coordinator.lastSetPageIndex = currentPageIndex
        }
        
        // Background color
        pageViewController.view.backgroundColor = UIColor(theme.backgroundColor)
        
        return pageViewController
    }
    
    func updateUIViewController(_ pageViewController: UIPageViewController, context: Context) {
        context.coordinator.parent = self
        
        // Update background color
        pageViewController.view.backgroundColor = UIColor(theme.backgroundColor)
        
        // Sync pages array
        context.coordinator.updatePagesIfNeeded()
        
        guard !pages.isEmpty else { return }
        
        // Get current displayed page
        guard let currentVC = pageViewController.viewControllers?.first as? SinglePageViewController,
              let currentPage = currentVC.page else {
            // No current VC - set initial page
            if currentPageIndex < pages.count {
                let newVC = context.coordinator.viewController(for: currentPageIndex)
                pageViewController.setViewControllers([newVC], direction: .forward, animated: false)
                context.coordinator.lastSetPageIndex = currentPageIndex
            }
            return
        }
        
        // Check if we need to navigate to a different page
        let displayedIndex = currentPage.id
        
        // ONLY navigate if:
        // 1. Index changed from outside (e.g., TOC, slider)
        // 2. Not during a user swipe
        // 3. The index actually differs from what's displayed
        if displayedIndex != currentPageIndex && 
           !context.coordinator.isUserSwiping &&
           currentPageIndex < pages.count {
            
            // Determine direction based on index comparison
            let direction: UIPageViewController.NavigationDirection = 
                currentPageIndex > displayedIndex ? .forward : .reverse
            
            let newVC = context.coordinator.viewController(for: currentPageIndex)
            
            // Use animated only for small jumps (adjacent pages), instant for large jumps
            let isAdjacentPage = abs(currentPageIndex - displayedIndex) <= 1
            
            pageViewController.setViewControllers(
                [newVC],
                direction: direction,
                animated: isAdjacentPage
            ) { completed in
                if completed {
                    context.coordinator.lastSetPageIndex = self.currentPageIndex
                }
            }
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }
    
    // MARK: - Coordinator
    
    class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        var parent: PageViewController
        
        // Track user swipe state to prevent interference with programmatic navigation
        var isUserSwiping = false
        
        // Track the last page we set programmatically
        var lastSetPageIndex = -1
        
        // Cache for view controllers (keeps ±2 pages)
        private var vcCache: [Int: SinglePageViewController] = [:]
        private let cacheRadius = 2
        
        init(parent: PageViewController) {
            self.parent = parent
        }
        
        /// Updates the pages reference and clears stale cache entries
        func updatePagesIfNeeded() {
            // Clear VCs that are now out of range
            let validIndices = Set(0..<parent.pages.count)
            vcCache = vcCache.filter { validIndices.contains($0.key) }
        }
        
        /// Creates or retrieves a cached view controller for a given page index
        func viewController(for index: Int) -> UIViewController {
            guard index >= 0 && index < parent.pages.count else {
                return UIViewController()
            }
            
            // Check cache first
            if let cached = vcCache[index] {
                // Update theme in case it changed
                cached.theme = parent.theme
                return cached
            }
            
            // Create new VC
            let page = parent.pages[index]
            let vc = SinglePageViewController()
            vc.page = page
            vc.theme = parent.theme
            vc.onTap = parent.onTap
            
            // Cache it
            vcCache[index] = vc
            
            // Preload adjacent pages in background
            preloadAdjacentPages(around: index)
            
            // Prune cache to keep only nearby pages
            pruneCache(around: index)
            
            return vc
        }
        
        private func preloadAdjacentPages(around index: Int) {
            for offset in [-1, 1] {
                let adjacentIndex = index + offset
                guard adjacentIndex >= 0 && adjacentIndex < parent.pages.count else { continue }
                
                if vcCache[adjacentIndex] == nil {
                    // Create in background
                    let page = parent.pages[adjacentIndex]
                    let vc = SinglePageViewController()
                    vc.page = page
                    vc.theme = parent.theme
                    vc.onTap = parent.onTap
                    vcCache[adjacentIndex] = vc
                }
            }
        }
        
        private func pruneCache(around index: Int) {
            let minKeep = max(0, index - cacheRadius)
            let maxKeep = min(parent.pages.count - 1, index + cacheRadius)
            
            vcCache = vcCache.filter { key, _ in
                key >= minKeep && key <= maxKeep
            }
        }
        
        // MARK: - DataSource
        
        func pageViewController(
            _ pageViewController: UIPageViewController,
            viewControllerBefore viewController: UIViewController
        ) -> UIViewController? {
            guard let host = viewController as? SinglePageViewController,
                  let page = host.page else {
                return nil
            }
            
            let index = page.id
            if index == 0 { 
                // At beginning of book
                return nil 
            }
            
            return self.viewController(for: index - 1)
        }
        
        func pageViewController(
            _ pageViewController: UIPageViewController,
            viewControllerAfter viewController: UIViewController
        ) -> UIViewController? {
            guard let host = viewController as? SinglePageViewController,
                  let page = host.page else {
                return nil
            }
            
            let index = page.id
            if index >= parent.pages.count - 1 { 
                // At end of book
                return nil 
            }
            
            return self.viewController(for: index + 1)
        }
        
        // MARK: - Delegate
        
        func pageViewController(
            _ pageViewController: UIPageViewController,
            willTransitionTo pendingViewControllers: [UIViewController]
        ) {
            // User started swiping
            isUserSwiping = true
        }
        
        func pageViewController(
            _ pageViewController: UIPageViewController,
            didFinishAnimating finished: Bool,
            previousViewControllers: [UIViewController],
            transitionCompleted completed: Bool
        ) {
            defer { isUserSwiping = false }
            
            if completed,
               let visibleVC = pageViewController.viewControllers?.first as? SinglePageViewController,
               let page = visibleVC.page {
                
                let newIndex = page.id
                lastSetPageIndex = newIndex
                
                // Haptic feedback for page turn
                Haptics.soft()
                
                // Check if at book boundaries
                if newIndex == 0 || newIndex == parent.pages.count - 1 {
                    Haptics.light() // Extra feedback at boundaries
                }
                
                // Update SwiftUI state
                DispatchQueue.main.async {
                    self.parent.currentPageIndex = newIndex
                }
            }
        }
    }
}

// MARK: - Single Page View Controller

/// A lightweight view controller to render a single page using UITextView (TextKit 2)
class SinglePageViewController: UIViewController, UIGestureRecognizerDelegate {
    var page: RenderPage?
    var theme: ReaderTheme?
    var onTap: ((Int, UUID?) -> Void)?
    
    private var textView: UITextView?
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        let tv = UITextView(usingTextLayoutManager: true)
        tv.isEditable = false
        tv.isSelectable = true
        tv.isScrollEnabled = false
        tv.textContainerInset = .zero
        tv.textContainer.lineFragmentPadding = 0
        
        if let theme = theme {
            view.backgroundColor = UIColor(theme.backgroundColor)
            tv.backgroundColor = UIColor(theme.backgroundColor)
        }
        
        // Set text from page
        if let page = page {
            tv.textContainerInset = page.contentInsets
            let charRange = page.range
            if charRange.location + charRange.length <= page.textStorage.length {
                tv.attributedText = page.textStorage.attributedSubstring(from: charRange)
            }
        }
        
        // Add Frame
        tv.frame = view.bounds
        tv.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        
        // Add gesture
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tap.delegate = self
        tv.addGestureRecognizer(tap)
        
        view.addSubview(tv)
        self.textView = tv
    }
    
    // Update theme if needed when view refreshes
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if let theme = theme {
            view.backgroundColor = UIColor(theme.backgroundColor)
            textView?.backgroundColor = UIColor(theme.backgroundColor)
        }
    }
    
    @objc func handleTap(_ gesture: UITapGestureRecognizer) {
        guard let page = page,
              let textView = gesture.view as? UITextView,
              let onTap = onTap else {
            return
        }
        
        let point = gesture.location(in: textView)
        
        // Use UITextView's standard hit testing
        if let tapPosition = textView.closestPosition(to: point) {
            let location = textView.offset(from: textView.beginningOfDocument, to: tapPosition)
            
            // Location is relative to the page substring, convert to global index
            let globalIndex = page.range.location + location
            
            // Get paragraph ID from the main text storage
            if globalIndex < page.textStorage.length {
                let paragraphId = page.textStorage.attribute(
                    .paragraphId,
                    at: globalIndex,
                    effectiveRange: nil
                ) as? UUID
                onTap(globalIndex, paragraphId)
            } else {
                onTap(-1, nil)
            }
        } else {
            onTap(-1, nil)
        }
    }
    
    // Allow tap alongside selection
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        return true
    }
}
