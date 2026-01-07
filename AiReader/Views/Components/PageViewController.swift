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
        // Only update if pages changed significantly or external index forced change
        context.coordinator.parent = self
        
        // Check if index changed externally (e.g. from TOC) and is not the current VC
        if let currentVC = pageViewController.viewControllers?.first as? UIHostingController<CoreTextReaderView>,
           let currentPage = currentVC.rootView.page as RenderPage? {
            
            // Check if page content needs refresh (re-pagination occurred)
            // We check if the textStorage represents the same object identity
            let isStale = (currentPage.id == currentPageIndex) && (pages.indices.contains(currentPageIndex)) && (currentPage.textStorage !== pages[currentPageIndex].textStorage)
            
            if currentPage.id != currentPageIndex || isStale {
                // Programmatic navigation
                 let direction: UIPageViewController.NavigationDirection = currentPageIndex > currentPage.id ? .forward : .reverse
                 let newVC = context.coordinator.viewController(for: currentPageIndex)
                 pageViewController.setViewControllers([newVC], direction: direction, animated: false) // No animation for jump
            }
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
            let view = CoreTextReaderView(
                page: page,
                theme: parent.theme,
                onTap: parent.onTap
            )
            
            let host = UIHostingController(rootView: view)
            host.view.backgroundColor = UIColor(parent.theme.backgroundColor)
            return host
        }
        
        // MARK: - DataSource
        
        func pageViewController(
            _ pageViewController: UIPageViewController,
            viewControllerBefore viewController: UIViewController
        ) -> UIViewController? {
            guard let host = viewController as? UIHostingController<CoreTextReaderView> else { return nil }
            let index = host.rootView.page.id
            
            if index == 0 { return nil }
            return self.viewController(for: index - 1)
        }
        
        func pageViewController(
            _ pageViewController: UIPageViewController,
            viewControllerAfter viewController: UIViewController
        ) -> UIViewController? {
            guard let host = viewController as? UIHostingController<CoreTextReaderView> else { return nil }
            let index = host.rootView.page.id
            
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
               let visibleVC = pageViewController.viewControllers?.first as? UIHostingController<CoreTextReaderView> {
                let newIndex = visibleVC.rootView.page.id
                // Update SwiftUI state asynchronously
                DispatchQueue.main.async {
                    self.parent.currentPageIndex = newIndex
                }
            }
        }
    }
}
