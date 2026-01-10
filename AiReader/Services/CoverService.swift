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
        
        // Fallback generation (NEW)
        let fallback = generateFallbackCover(for: book)
        cache.setObject(fallback, forKey: key)
        return fallback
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
                    if let image = self.downsampledImage(at: coverURL, targetWidth: AppConfiguration.UI.coverThumbnailWidth) {
                        return (key, image)
                    }
                    // Generate fallback in background if load fails
                    let fallback = self.generateFallbackCover(for: book)
                    return (key, fallback)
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
    
    /// Generates a fallback cover image with a gradient and the first letter of the book title.
    private func generateFallbackCover(for book: Book) -> UIImage {
        let width = AppConfiguration.UI.coverThumbnailWidth
        let height = width * 1.5 // 2:3 aspect ratio
        let size = CGSize(width: width, height: height)
        let renderer = UIGraphicsImageRenderer(size: size)
        
        return renderer.image { context in
            let ctx = context.cgContext
            
            // 1. Generate Gradient Colors based on title hash
            let stableHash = book.title.utf8.reduce(0) { $0 + Int($1) }
            let index = stableHash % 6
            
            let colors: [CGColor]
            switch index {
            case 0: colors = [UIColor.systemBlue.cgColor, UIColor.systemPurple.cgColor]
            case 1: colors = [UIColor.systemGreen.cgColor, UIColor.systemTeal.cgColor]
            case 2: colors = [UIColor.systemOrange.cgColor, UIColor.systemRed.cgColor]
            case 3: colors = [UIColor.systemPink.cgColor, UIColor.systemPurple.cgColor]
            case 4: colors = [UIColor.systemCyan.cgColor, UIColor.systemBlue.cgColor]
            default: colors = [UIColor.systemMint.cgColor, UIColor.systemGreen.cgColor]
            }
            
            // 2. Draw Gradient
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: [0, 1]) {
                ctx.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: 0, y: height),
                    options: []
                )
            }
            
            // 3. Draw Letter
            let letter = book.title.prefix(1).uppercased()
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: width * 0.4, weight: .bold),
                .foregroundColor: UIColor.white.withAlphaComponent(0.9)
            ]
            
            let string = NSAttributedString(string: letter, attributes: attributes)
            let textSize = string.size()
            let textRect = CGRect(
                x: (width - textSize.width) / 2,
                y: (height - textSize.height) / 2,
                width: textSize.width,
                height: textSize.height
            )
            
            string.draw(in: textRect)
            
            // 4. Draw Border (optional, for aesthetics)
            ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.2).cgColor)
            ctx.setLineWidth(1)
            ctx.stroke(CGRect(origin: .zero, size: size))
        }
    }
}
