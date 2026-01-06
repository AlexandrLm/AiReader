//
//  PageViewController.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/06.
//

import SwiftUI
import UIKit

struct PageViewController: UIViewControllerRepresentable {
    var pages: [Page]
    @Binding var currentPageIndex: Int
    
    // Config needed for the child views
    let theme: ReaderTheme
    let fontSize: Double
    let fontDesign: ReaderFont
    let lineSpacing: Double
    let paragraphSpacing: Double
    let width: CGFloat
    
    // New Params
    let totalPages: Int
    @ObservedObject var translationManager: TranslationManager
    let showTranslationMode: Bool
    let parallelMode: Bool
    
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
        // This is tricky because SwiftUI updates frequently.
        
        // If theme changed, we might need to recreate controllers? 
        // Or just let SwiftUI handle it via HostController updates?
        // HostingControllers update their rootView automatically if valid.
        
        // Check if index changed externally (e.g. from TOC) and is not the current VC
        if let currentVC = pageViewController.viewControllers?.first as? UIHostingController<SinglePageView>,
           let currentPage = currentVC.rootView.page as Page? {
            
            if currentPage.index != currentPageIndex {
                // Programmatic navigation
                 let direction: UIPageViewController.NavigationDirection = currentPageIndex > currentPage.index ? .forward : .reverse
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
            let view = SinglePageView(
                page: page,
                theme: parent.theme,
                fontSize: parent.fontSize,
                fontDesign: parent.fontDesign,
                lineSpacing: parent.lineSpacing,
                paragraphSpacing: parent.paragraphSpacing,
                width: parent.width,
                totalPages: parent.totalPages,
                translationManager: parent.translationManager,
                showTranslationMode: parent.showTranslationMode,
                parallelMode: parent.parallelMode
            )
            
            let host = UIHostingController(rootView: view)
            host.view.backgroundColor = UIColor(parent.theme.backgroundColor)
            // Store index to recover later? Not strictly needed if we check page.index
            return host
        }
        
        // MARK: - DataSource
        
        func pageViewController(
            _ pageViewController: UIPageViewController,
            viewControllerBefore viewController: UIViewController
        ) -> UIViewController? {
            guard let host = viewController as? UIHostingController<SinglePageView> else { return nil }
            let index = host.rootView.page.index
            
            if index == 0 { return nil }
            return self.viewController(for: index - 1)
        }
        
        func pageViewController(
            _ pageViewController: UIPageViewController,
            viewControllerAfter viewController: UIViewController
        ) -> UIViewController? {
            guard let host = viewController as? UIHostingController<SinglePageView> else { return nil }
            let index = host.rootView.page.index
            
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
               let visibleVC = pageViewController.viewControllers?.first as? UIHostingController<SinglePageView> {
                let newIndex = visibleVC.rootView.page.index
                // Update SwiftUI state asynchronously
                DispatchQueue.main.async {
                    self.parent.currentPageIndex = newIndex
                }
            }
        }
    }
}
