import SwiftUI
import UIKit

struct PageViewController: UIViewControllerRepresentable {
    var pages: [RenderPage]
    let sharedTextStorage: NSTextStorage?
    @Binding var currentPageIndex: Int
    let updateVersion: Int
    let theme: ReaderTheme
    var onTap: ((Int, UUID?, Bool) -> Void)?
    var onTapFootnote: ((String) -> Void)?
    var onAddToGlossary: ((String) -> Void)?
    var onTranslateSelection: ((String) -> Void)?
    var onShareQuote: ((String) -> Void)?
    var onHighlightSelection: ((String, AnnotationColor, UUID, Int, Int) -> Void)?
    var onAddNote: ((String, UUID, Int, Int) -> Void)?
    var onHoldParagraph: ((UUID) -> Void)?
    var onReleaseParagraph: (() -> Void)?
    
    // Add page turn callback
    var onPageTurn: ((Bool) -> Void)? = nil 
    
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
                currentVC.configure(page: updatedPage, textStorage: sharedTextStorage, theme: theme)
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
            
            // If the structure of the pages changed (e.g. translation loaded), we suppress the turn animation
            // to avoid a jarring jump from the text expanding.
            let isLayoutRecalculation = context.coordinator.lastUpdateVersion != updateVersion
            let isAdjacentPage = abs(currentPageIndex - displayedIndex) <= 1
            let shouldAnimate = isAdjacentPage && !isLayoutRecalculation
            
            pageViewController.setViewControllers(
                [newVC],
                direction: direction,
                animated: shouldAnimate
            ) { completed in
                if completed {
                    context.coordinator.lastSetPageIndex = self.currentPageIndex
                }
            }
        }
        
        // Update the tracked version
        context.coordinator.lastUpdateVersion = updateVersion
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }
    
    class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        var parent: PageViewController
        var isUserSwiping = false
        var lastSetPageIndex = -1
        var lastUpdateVersion = 0
        
        // Cache for view controllers (±3 pages for smooth navigation)
        private var vcCache: [Int: SinglePageViewController] = [:]
        private let cacheRadius = 4
        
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
                    vc.configure(page: newPages[index], textStorage: parent.sharedTextStorage, theme: theme)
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
            vc.sharedTextStorage = parent.sharedTextStorage
            vc.theme = parent.theme
            vc.onTap = parent.onTap
            vc.onTapFootnote = parent.onTapFootnote
            vc.onAddToGlossary = parent.onAddToGlossary
            vc.onTranslateSelection = parent.onTranslateSelection
            vc.onShareQuote = parent.onShareQuote
            vc.onHighlightSelection = parent.onHighlightSelection
            vc.onAddNote = parent.onAddNote
            vc.onHoldParagraph = parent.onHoldParagraph
            vc.onReleaseParagraph = parent.onReleaseParagraph
            
            vc.onPageTurn = { [weak self] isNext in
                guard let self = self else { return }
                DispatchQueue.main.async {
                    if isNext {
                        if self.parent.currentPageIndex < self.parent.pages.count - 1 {
                            self.parent.currentPageIndex += 1
                        }
                    } else {
                        if self.parent.currentPageIndex > 0 {
                            self.parent.currentPageIndex -= 1
                        }
                    }
                }
            }
            
            vcCache[index] = vc
            preloadAdjacentPages(around: index)
            pruneCache(around: index)
            
            return vc
        }
        
        /// Preloads adjacent pages asynchronously for smoother navigation
        private func preloadAdjacentPages(around index: Int) {
            // Preload ±3 pages for better experience
            let offsets = [-3, -2, -1, 1, 2, 3]
            
            for offset in offsets {
                let adjacentIndex = index + offset
                guard adjacentIndex >= 0 && adjacentIndex < parent.pages.count else { continue }
                
                if vcCache[adjacentIndex] == nil {
                    let page = parent.pages[adjacentIndex]
                    let vc = SinglePageViewController()
                    vc.page = page
                    vc.sharedTextStorage = parent.sharedTextStorage
                    vc.theme = parent.theme
                    vc.onTap = parent.onTap
                    vc.onTapFootnote = parent.onTapFootnote
                    vc.onAddToGlossary = parent.onAddToGlossary
                    vc.onTranslateSelection = parent.onTranslateSelection
                    vc.onShareQuote = parent.onShareQuote
                    vc.onHighlightSelection = parent.onHighlightSelection
                    vc.onAddNote = parent.onAddNote
                    vc.onHoldParagraph = parent.onHoldParagraph
                    vc.onReleaseParagraph = parent.onReleaseParagraph
                    
                    vc.onPageTurn = { [weak self] isNext in
                        guard let self = self else { return }
                        DispatchQueue.main.async {
                            if isNext {
                                if self.parent.currentPageIndex < self.parent.pages.count - 1 {
                                    self.parent.currentPageIndex += 1
                                }
                            } else {
                                if self.parent.currentPageIndex > 0 {
                                    self.parent.currentPageIndex -= 1
                                }
                            }
                        }
                    }
                    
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
                
                // Enhanced haptics based on position
                if newIndex == 0 {
                    // Start of book - distinctive double tap
                    Haptics.rigid()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                        Haptics.light()
                    }
                } else if newIndex == parent.pages.count - 1 {
                    // End of book - distinctive double tap
                    Haptics.rigid()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                        Haptics.light()
                    }
                } else {
                    // Normal page turn
                    Haptics.soft()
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
    var sharedTextStorage: NSTextStorage?
    var theme: ReaderTheme?
    var onTap: ((Int, UUID?, Bool) -> Void)?
    var onTapFootnote: ((String) -> Void)?
    var onAddToGlossary: ((String) -> Void)?
    var onTranslateSelection: ((String) -> Void)?
    var onShareQuote: ((String) -> Void)?
    var onHighlightSelection: ((String, AnnotationColor, UUID, Int, Int) -> Void)?
    var onAddNote: ((String, UUID, Int, Int) -> Void)?
    var onHoldParagraph: ((UUID) -> Void)?
    var onReleaseParagraph: (() -> Void)?
    
    var onPageTurn: ((Bool) -> Void)?
    
    private var textView: ReaderUITextView?
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        let tv = ReaderUITextView(usingTextLayoutManager: true)
        tv.isEditable = false
        tv.isSelectable = true
        tv.isScrollEnabled = false
        tv.textContainerInset = .zero
        tv.textContainer.lineFragmentPadding = 0
        
        if let theme = theme {
            view.backgroundColor = UIColor(theme.backgroundColor)
            tv.backgroundColor = UIColor(theme.backgroundColor)
        }
        
        if let page = page, let storage = sharedTextStorage {
            tv.textContainerInset = page.contentInsets
            let charRange = page.range
            if charRange.location + charRange.length <= storage.length {
                tv.attributedText = storage.attributedSubstring(from: charRange)
            }
        }
        
        tv.frame = view.bounds
        tv.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tap.delegate = self
        tap.cancelsTouchesInView = false
        tv.addGestureRecognizer(tap)
        
        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPress.delegate = self
        longPress.minimumPressDuration = 0.35
        tv.addGestureRecognizer(longPress)
        
        tv.onAddToGlossary = onAddToGlossary
        tv.onCustomTranslate = onTranslateSelection
        tv.onShareQuote = onShareQuote
        tv.onHighlightSelection = onHighlightSelection
        tv.onAddNote = onAddNote
        
        view.addSubview(tv)
        self.textView = tv
        
        // Accessibility configuration
        if let page = page {
            view.accessibilityLabel = String(localized: "Страница \(page.id + 1)")
            view.accessibilityHint = String(localized: "Проведите влево или вправо для перелистывания")
        }
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if let theme = theme {
            view.backgroundColor = UIColor(theme.backgroundColor)
            textView?.backgroundColor = UIColor(theme.backgroundColor)
        }
    }
    
    func configure(page: RenderPage, textStorage: NSTextStorage?, theme: ReaderTheme) {
        let themeChanged = self.theme?.rawValue != theme.rawValue
        let rangeChanged = self.page?.range != page.range
        
        self.page = page
        self.sharedTextStorage = textStorage
        self.theme = theme
        
        guard let textView = textView else { return }
        
        // Smooth theme transition when theme changes
        if themeChanged {
            UIView.animate(withDuration: 0.25, delay: 0, options: .curveEaseInOut) {
                self.view.backgroundColor = UIColor(theme.backgroundColor)
                textView.backgroundColor = UIColor(theme.backgroundColor)
            }
        } else {
            view.backgroundColor = UIColor(theme.backgroundColor)
            textView.backgroundColor = UIColor(theme.backgroundColor)
        }
        
        textView.textContainerInset = page.contentInsets
        
        // Only update text content if range actually changed (avoid redundant NSTextStorage copies)
        guard rangeChanged else { return }
        
        let charRange = page.range
        if let storage = textStorage, charRange.location + charRange.length <= storage.length {
            let newContent = storage.attributedSubstring(from: charRange)
            // Use crossfade for smooth visual transition when content updates
            UIView.transition(with: textView, duration: 0.15, options: [.transitionCrossDissolve, .allowUserInteraction]) {
                textView.attributedText = newContent
            }
        }
    }
    
    @objc func handleTap(_ gesture: UITapGestureRecognizer) {
        let viewWidth = view.bounds.width
        let pointInView = gesture.location(in: view)
        let isCenterTap = pointInView.x > viewWidth * 0.2 && pointInView.x < viewWidth * 0.8
        
        if !isCenterTap {
            let isNext = pointInView.x > viewWidth * 0.8
            onPageTurn?(isNext)
            return
        }
        
        // Always call onTap even if page/textView is not available
        guard let onTap = onTap else { return }
        
        guard let page = page,
              let storage = sharedTextStorage,
              let textView = gesture.view as? UITextView else {
            // Still trigger the tap callback for UI toggle
            onTap(-1, nil, isCenterTap)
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
            
            if globalIndex < storage.length {
                // Check for footnote
                if let footnoteId = storage.attribute(.footnoteId, at: globalIndex, effectiveRange: nil) as? String {
                    onTapFootnote?(footnoteId)
                    return
                }
                
                let paragraphId = storage.attribute(
                    .paragraphId,
                    at: globalIndex,
                    effectiveRange: nil
                ) as? UUID
                
                onTap(globalIndex, paragraphId, isCenterTap)
            } else {
                onTap(-1, nil, isCenterTap)
            }
        } else {
            onTap(-1, nil, isCenterTap)
        }
    }
    
    @objc func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard let textView = gesture.view as? ReaderUITextView else { return }
        
        let point = gesture.location(in: textView)
        
        if gesture.state == .began {
            if let tapPosition = textView.closestPosition(to: point) {
                let location = textView.offset(from: textView.beginningOfDocument, to: tapPosition)
                
                if let page = page {
                    let globalIndex = page.range.location + location
                    if let storage = sharedTextStorage, globalIndex < storage.length {
                        if let paragraphId = storage.attribute(
                            .paragraphId,
                            at: globalIndex,
                            effectiveRange: nil
                        ) as? UUID {
                            onHoldParagraph?(paragraphId)
                        }
                    }
                }
            }
        } else if gesture.state == .ended || gesture.state == .cancelled || gesture.state == .failed {
            onReleaseParagraph?()
        }
    }
    
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        return true
    }
}
