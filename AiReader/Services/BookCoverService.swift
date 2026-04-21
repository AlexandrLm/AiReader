import Foundation
import SwiftUI
import ImageIO
import os

/// Handles cover image loading, caching, and saving.
@MainActor
class BookCoverService {
    
    // Cover cache - nonisolated to avoid MainActor isolation issues in Swift 6
    private nonisolated(unsafe) let coverCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = AppConfiguration.UI.coverCacheLimit
        return cache
    }()
    
    /// Load cover image for a book, using cache when available.
    func loadCover(for book: Book) -> UIImage? {
        let key = book.fileName as NSString
        if let cached = coverCache.object(forKey: key) { return cached }
        
        let coverURL = book.coverUrl
        if let image = downsampledImage(at: coverURL, targetWidth: AppConfiguration.UI.coverThumbnailWidth) {
            coverCache.setObject(image, forKey: key)
            return image
        }
        
        return nil
    }
    
    /// Preload cover images for a batch of books.
    func preloadCovers(for books: [Book], limit: Int = AppConfiguration.Performance.coverPreloadLimit) async {
        let booksToPreload = Array(books.prefix(limit))
        
        for book in booksToPreload {
            let key = book.fileName as NSString
            
            if coverCache.object(forKey: key) != nil {
                continue
            }
            
            if let image = downsampledImage(at: book.coverUrl, targetWidth: AppConfiguration.UI.coverThumbnailWidth) {
                coverCache.setObject(image, forKey: key)
            }
        }
    }
    
    /// Update the cover image for a book.
    func updateCover(for book: Book, image: UIImage) throws {
        guard let data = image.jpegData(compressionQuality: 0.8) else { return }
        try data.write(to: book.coverUrl)
        clearCache(for: book)
    }
    
    /// Clear cached cover for a specific book.
    func clearCache(for book: Book) {
        coverCache.removeObject(forKey: book.fileName as NSString)
    }
    
    // MARK: - Private
    
    /// Downsample image to target width while preserving aspect ratio.
    /// This reduces memory footprint significantly for large cover images.
    private func downsampledImage(at url: URL, targetWidth: CGFloat) -> UIImage? {
        // Check if file exists before attempting to open it to avoid ImageIO console errors
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        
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
            kCGImageSourceThumbnailMaxPixelSize: targetWidth * 3
        ]
        
        guard let downsampledImage = CGImageSourceCreateThumbnailAtIndex(source, 0, downsampleOptions as CFDictionary) else {
            do {
                let data = try Data(contentsOf: url)
                return UIImage(data: data)
            } catch {
                Log.general.debug("Fallback cover load failed: \(error.localizedDescription)")
            }
            return nil
        }
        
        return UIImage(cgImage: downsampledImage)
    }
}
