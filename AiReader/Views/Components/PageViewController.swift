//
//  PageViewController.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/06.
//

import SwiftUI
import UIKit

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
            options: nil
        )
        pageViewController.dataSource = context.coordinator
        pageViewController.delegate = context.coordinator
        
        // Initial Page
        if !pages.isEmpty, currentPageIndex < pages.count {
            let initialVC = context.coordinator.viewController(for: currentPageIndex)
            pageViewController.setViewControllers([initialVC], direction: .forward, animated: false)
        }
        
        // Background color
        pageViewController.view.backgroundColor = UIColor(theme.backgroundColor)
        
        return pageViewController
    }
    
    func updateUIViewController(_ pageViewController: UIPageViewController, context: Context) {
        context.coordinator.parent = self
        
        // Update background color
        pageViewController.view.backgroundColor = UIColor(theme.backgroundColor)
        
        // Check if index changed externally (e.g. from TOC) and is not the current VC
        if let currentVC = pageViewController.viewControllers?.first as? SinglePageViewController,
           let currentPage = currentVC.page {
            
            // Check if page content needs refresh (re-pagination occurred)
            // FIX (NEW): Use version UUID instead of identity comparison (===)
            // Identity comparison can fail due to memory reuse of NSTextStorage
            let isStale = (currentPage.id == currentPageIndex) && 
                          pages.indices.contains(currentPageIndex) && 
                          (currentPage.version != pages[currentPageIndex].version)
            
            if currentPage.id != currentPageIndex || isStale {
                // Programmatic navigation
                 let direction: UIPageViewController.NavigationDirection = currentPageIndex > currentPage.id ? .forward : .reverse
                 let newVC = context.coordinator.viewController(for: currentPageIndex)
                 pageViewController.setViewControllers([newVC], direction: direction, animated: false) // No animation for jump
            }
        } else if (pageViewController.viewControllers?.isEmpty ?? true) && !pages.isEmpty {
            // Initial load or recovery
            let newVC = context.coordinator.viewController(for: currentPageIndex)
            pageViewController.setViewControllers([newVC], direction: .forward, animated: false)
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }
    
    class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        var parent: PageViewController
        
        init(parent: PageViewController) {
            self.parent = parent
        }
        
        func viewController(for index: Int) -> UIViewController {
            guard index >= 0 && index < parent.pages.count else { return UIViewController() }
            
            let page = parent.pages[index]
            
            // Use lightweight UIViewController instead of UIHostingController
            let vc = SinglePageViewController()
            vc.page = page
            vc.theme = parent.theme
            vc.onTap = parent.onTap
            return vc
        }
        
        // MARK: - DataSource
        
        func pageViewController(
            _ pageViewController: UIPageViewController,
            viewControllerBefore viewController: UIViewController
        ) -> UIViewController? {
            guard let host = viewController as? SinglePageViewController, let page = host.page else { return nil }
            let index = page.id
            
            if index == 0 { return nil }
            return self.viewController(for: index - 1)
        }
        
        func pageViewController(
            _ pageViewController: UIPageViewController,
            viewControllerAfter viewController: UIViewController
        ) -> UIViewController? {
            guard let host = viewController as? SinglePageViewController, let page = host.page else { return nil }
            let index = page.id
            
            if index >= parent.pages.count - 1 { return nil }
            return self.viewController(for: index + 1)
        }
        
        // MARK: - Delegate
        
        func pageViewController(
            _ pageViewController: UIPageViewController,
            didFinishAnimating finished: Bool,
            previousViewControllers: [UIViewController],
            transitionCompleted completed: Bool
        ) {
            if completed,
               let visibleVC = pageViewController.viewControllers?.first as? SinglePageViewController,
               let page = visibleVC.page {
                let newIndex = page.id
                // Update SwiftUI state asynchronously
                DispatchQueue.main.async {
                    self.parent.currentPageIndex = newIndex
                }
            }
        }
    }
}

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
        guard let page = page, let textView = gesture.view as? UITextView, let onTap = onTap else { return }
        
        let point = gesture.location(in: textView)
        
        // Use UITextView's standard hit testing
        if let tapPosition = textView.closestPosition(to: point) {
            let location = textView.offset(from: textView.beginningOfDocument, to: tapPosition)
            
            // Location is relative to the page substring, convert to global index
            let globalIndex = page.range.location + location
            
            // Get paragraph ID from the main text storage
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
    
    // Allow tap alongside selection
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        return true
    }
}
