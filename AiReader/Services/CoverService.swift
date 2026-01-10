//
//  CoverService.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/11.
//

import Foundation
import UIKit

/// Service responsible for loading, caching, and managing book cover images.
/// Extracted from BookManager for better separation of concerns.
final class CoverService: Sendable {
    
    /// Shared instance for cover management
    static let shared = CoverService()
    
    /// In-memory cache for cover images
    private let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = AppConfiguration.UI.coverCacheLimit
        return cache
    }()
    
    private init() {}
    
    // MARK: - Public API
    
    /// Loads a cover image for a book, using cache when available.
    /// - Parameter book: The book to load the cover for
    /// - Returns: The cover image, or nil if not available
    func loadCover(for book: Book) -> UIImage? {
        let key = book.fileName as NSString
        
        // Check cache first
        if let cached = cache.object(forKey: key) {
            return cached
        }
        
        // Load and cache
        let coverURL = book.coverUrl
        if let image = downsampledImage(at: coverURL, targetWidth: AppConfiguration.UI.coverThumbnailWidth) {
            cache.setObject(image, forKey: key)
            return image
        }
        
        return nil
    }
    
    /// Preloads covers for a batch of books in parallel.
    /// - Parameters:
    ///   - books: Array of books to preload covers for
    ///   - limit: Maximum number of covers to preload
    func preloadCovers(for books: [Book], limit: Int = AppConfiguration.Performance.coverPreloadLimit) async {
        let booksToPreload = Array(books.prefix(limit))
        
        await withTaskGroup(of: (NSString, UIImage?).self) { group in
            for book in booksToPreload {
                let key = book.fileName as NSString
                
                // Skip if already cached
                if cache.object(forKey: key) != nil {
                    continue
                }
                
                let coverURL = book.coverUrl
                
                group.addTask {
                    let image = self.downsampledImage(at: coverURL, targetWidth: AppConfiguration.UI.coverThumbnailWidth)
                    return (key, image)
                }
            }
            
            // Collect results and cache
            for await (key, image) in group {
                if let image = image {
                    cache.setObject(image, forKey: key)
                }
            }
        }
    }
    
    /// Clears the cover cache
    func clearCache() {
        cache.removeAllObjects()
    }
    
    /// Removes a specific cover from cache
    /// - Parameter book: The book whose cover to remove
    func removeCover(for book: Book) {
        let key = book.fileName as NSString
        cache.removeObject(forKey: key)
    }
    
    // MARK: - Private Helpers
    
    /// Downsample image to target width while preserving aspect ratio.
    /// This reduces memory footprint significantly for large cover images.
    private func downsampledImage(at url: URL, targetWidth: CGFloat) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options as CFDictionary) else {
            return nil
        }
        
        let downsampleOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: targetWidth * UIScreen.main.scale
        ]
        
        guard let downsampledImage = CGImageSourceCreateThumbnailAtIndex(source, 0, downsampleOptions as CFDictionary) else {
            // Fallback to standard loading if downsampling fails
            if let data = try? Data(contentsOf: url) {
                return UIImage(data: data)
            }
            return nil
        }
        
        return UIImage(cgImage: downsampledImage)
    }
}
