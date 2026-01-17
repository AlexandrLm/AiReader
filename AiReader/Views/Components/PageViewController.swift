import SwiftUI
import UIKit

/// A UIViewControllerRepresentable that wraps UIPageViewController for book-like page turning.
///
/// Improvements:
/// - Fixed page flipping direction inconsistency
/// - Added user swipe tracking to avoid interference with programmatic navigation
/// - Implemented view controller caching and preloading
/// - Integrated haptic feedback on page turns
struct PageViewController: UIViewControllerRepresentable {
    var pages: [RenderPage]
    @Binding var currentPageIndex: Int
    let theme: ReaderTheme
    var onTap: ((Int, UUID?) -> Void)?
    
    func makeUIViewController(context: Context) -> UIPageViewController {
        let pageViewController = UIPageViewController(
            transitionStyle: .pageCurl,
            navigationOrientation: .horizontal,
            options: [.spineLocation: NSNumber(value: UIPageViewController.SpineLocation.min.rawValue)]
        )
        pageViewController.dataSource = context.coordinator
        pageViewController.delegate = context.coordinator
        
        if !pages.isEmpty, currentPageIndex < pages.count {
            let initialVC = context.coordinator.viewController(for: currentPageIndex)
            pageViewController.setViewControllers([initialVC], direction: .forward, animated: false)
            context.coordinator.lastSetPageIndex = currentPageIndex
        }
        
        pageViewController.view.backgroundColor = UIColor(theme.backgroundColor)
        return pageViewController
    }
    
    func updateUIViewController(_ pageViewController: UIPageViewController, context: Context) {
        context.coordinator.parent = self
        pageViewController.view.backgroundColor = UIColor(theme.backgroundColor)
        context.coordinator.updatePagesIfNeeded()
        
        guard !pages.isEmpty else { return }
        
        // Check if the current page content needs updating (e.g. font size changed)
        if let currentVC = pageViewController.viewControllers?.first as? SinglePageViewController,
           let currentPage = currentVC.page {
            
            let currentIndex = currentPage.id
            if currentIndex < pages.count {
                // Always update the current visible page with the latest data from 'pages'
                // This ensures settings changes (font, etc.) are applied immediately
                let updatedPage = pages[currentIndex]
                currentVC.configure(page: updatedPage, theme: theme)
            }
        }
        
        // Update all cached view controllers to ensure consistency (e.g. adjacent preloaded pages)
        context.coordinator.updateCachedPages(with: pages, theme: theme)
        
        guard let currentVC = pageViewController.viewControllers?.first as? SinglePageViewController,
              let currentPage = currentVC.page else {
            if currentPageIndex < pages.count {
                let newVC = context.coordinator.viewController(for: currentPageIndex)
                pageViewController.setViewControllers([newVC], direction: .forward, animated: false)
                context.coordinator.lastSetPageIndex = currentPageIndex
            }
            return
        }
        
        let displayedIndex = currentPage.id
        if displayedIndex != currentPageIndex && 
           !context.coordinator.isUserSwiping &&
           currentPageIndex < pages.count {
            
            let direction: UIPageViewController.NavigationDirection = 
                currentPageIndex > displayedIndex ? .forward : .reverse
            
            let newVC = context.coordinator.viewController(for: currentPageIndex)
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
    
    class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        var parent: PageViewController
        var isUserSwiping = false
        var lastSetPageIndex = -1
        
        // Cache for view controllers (±2 pages)
        private var vcCache: [Int: SinglePageViewController] = [:]
        private let cacheRadius = 2
        
        init(parent: PageViewController) {
            self.parent = parent
        }
        
        func updatePagesIfNeeded() {
            let validIndices = Set(0..<parent.pages.count)
            vcCache = vcCache.filter { validIndices.contains($0.key) }
        }
        
        func updateCachedPages(with newPages: [RenderPage], theme: ReaderTheme) {
            for (index, vc) in vcCache {
                if index < newPages.count {
                    vc.configure(page: newPages[index], theme: theme)
                }
            }
        }
        
        func viewController(for index: Int) -> UIViewController {
            guard index >= 0 && index < parent.pages.count else {
                return UIViewController()
            }
            
            if let cached = vcCache[index] {
                cached.theme = parent.theme
                return cached
            }
            
            let page = parent.pages[index]
            let vc = SinglePageViewController()
            vc.page = page
            vc.theme = parent.theme
            vc.onTap = parent.onTap
            
            vcCache[index] = vc
            preloadAdjacentPages(around: index)
            pruneCache(around: index)
            
            return vc
        }
        
        private func preloadAdjacentPages(around index: Int) {
            for offset in [-1, 1] {
                let adjacentIndex = index + offset
                guard adjacentIndex >= 0 && adjacentIndex < parent.pages.count else { continue }
                
                if vcCache[adjacentIndex] == nil {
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
        
        func pageViewController(
            _ pageViewController: UIPageViewController,
            viewControllerBefore viewController: UIViewController
        ) -> UIViewController? {
            guard let host = viewController as? SinglePageViewController,
                  let page = host.page else {
                return nil
            }
            
            let index = page.id
            if index == 0 { return nil }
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
            if index >= parent.pages.count - 1 { return nil }
            return self.viewController(for: index + 1)
        }
        
        func pageViewController(
            _ pageViewController: UIPageViewController,
            willTransitionTo pendingViewControllers: [UIViewController]
        ) {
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
                
                Haptics.soft()
                if newIndex == 0 || newIndex == parent.pages.count - 1 {
                    Haptics.light()
                }
                
                DispatchQueue.main.async {
                    self.parent.currentPageIndex = newIndex
                }
            }
        }
    }
}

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
        
        if let page = page {
            tv.textContainerInset = page.contentInsets
            let charRange = page.range
            if charRange.location + charRange.length <= page.textStorage.length {
                tv.attributedText = page.textStorage.attributedSubstring(from: charRange)
            }
        }
        
        tv.frame = view.bounds
        tv.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tap.delegate = self
        tap.cancelsTouchesInView = false
        tv.addGestureRecognizer(tap)
        
        view.addSubview(tv)
        self.textView = tv
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if let theme = theme {
            view.backgroundColor = UIColor(theme.backgroundColor)
            textView?.backgroundColor = UIColor(theme.backgroundColor)
        }
    }
    
    func configure(page: RenderPage, theme: ReaderTheme) {
        self.page = page
        self.theme = theme
        
        guard let textView = textView else { return }
        
        view.backgroundColor = UIColor(theme.backgroundColor)
        textView.backgroundColor = UIColor(theme.backgroundColor)
        
        textView.textContainerInset = page.contentInsets
        let charRange = page.range
        // Ensure we don't crash if range is somehow out of bounds (though it shouldn't be with correct logic)
        if charRange.location + charRange.length <= page.textStorage.length {
            textView.attributedText = page.textStorage.attributedSubstring(from: charRange)
        }
    }
    
    @objc func handleTap(_ gesture: UITapGestureRecognizer) {
        // Always call onTap even if page/textView is not available
        guard let onTap = onTap else { return }
        
        guard let page = page,
              let textView = gesture.view as? UITextView else {
            // Still trigger the tap callback for UI toggle
            onTap(-1, nil)
            return
        }
        
        // Check if there's an active text selection - don't toggle controls if selecting
        if let selectedRange = textView.selectedTextRange, !selectedRange.isEmpty {
            return
        }
        
        let point = gesture.location(in: textView)
        
        if let tapPosition = textView.closestPosition(to: point) {
            let location = textView.offset(from: textView.beginningOfDocument, to: tapPosition)
            let globalIndex = page.range.location + location
            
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
    
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        return true
    }
}
