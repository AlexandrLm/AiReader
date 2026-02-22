import Foundation
import os
import CryptoKit

extension String {
    var sha256: String {
        let digest = SHA256.hash(data: Data(self.utf8))
        return digest.compactMap { String(format: "%02x", $0) }.joined()
    }
}

/// A manager responsible for caching calculated pagination results to disk.
class PaginationCacheManager {
    static let shared = PaginationCacheManager()
    private let cacheQueue = DispatchQueue(label: "com.aireader.paginationcache", qos: .background)
    private let fileManager = FileManager.default
    
    private var cacheDirectory: URL {
        let urls = fileManager.urls(for: .cachesDirectory, in: .userDomainMask)
        let dir = urls[0].appendingPathComponent("PaginationCache")
        if !fileManager.fileExists(atPath: dir.path) {
            do {
                try fileManager.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
            } catch {
                Log.layout.error("Failed to create pagination cache directory: \(error.localizedDescription)")
            }
        }
        return dir
    }
    
    struct CachedLayout: Codable {
        let pages: [RenderPage]
        let paragraphRanges: [NSRangeCodable]
        let paragraphIndexMap: [UUID: Int]
    }
    
    struct NSRangeCodable: Codable {
        let location: Int
        let length: Int
        
        init(range: NSRange) {
            self.location = range.location
            self.length = range.length
        }
        
        var nsRange: NSRange {
            return NSRange(location: location, length: length)
        }
    }
    
    private func fileUrl(for key: TextLayoutEngine.LayoutCacheKey) -> URL {
        // Create a unique hash string from the key components
        // Assuming string representation or hashValue is unique enough
        // but LayoutCacheKey hashValue can change per execution, so we need a stable string
        let stableString = "\(key.bookId.uuidString)_\(key.fontSize)_\(key.fontDesign.rawValue)_\(key.themeRaw)_\(key.pageSize.width)x\(key.pageSize.height)_\(key.isPagedMode)_\(key.translationsHash)_\(key.glossaryHash)"
        let filename = stableString.sha256 + ".json"
        return cacheDirectory.appendingPathComponent(filename)
    }
    
    func save(pages: [RenderPage], paragraphRanges: [NSRange], paragraphIndexMap: [UUID: Int], for key: TextLayoutEngine.LayoutCacheKey) {
        let url = fileUrl(for: key)
        let rangesCodable = paragraphRanges.map { NSRangeCodable(range: $0) }
        let layout = CachedLayout(pages: pages, paragraphRanges: rangesCodable, paragraphIndexMap: paragraphIndexMap)
        
        cacheQueue.async {
            do {
                let data = try JSONEncoder().encode(layout)
                try data.write(to: url, options: .atomic)
            } catch {
                Log.layout.error("Failed to save pagination cache: \(error.localizedDescription)")
            }
        }
    }
    
    func load(for key: TextLayoutEngine.LayoutCacheKey) -> (pages: [RenderPage], paragraphRanges: [NSRange], paragraphIndexMap: [UUID: Int])? {
        let url = fileUrl(for: key)
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        
        do {
            let data = try Data(contentsOf: url)
            let layout = try JSONDecoder().decode(CachedLayout.self, from: data)
            let ranges = layout.paragraphRanges.map { $0.nsRange }
            Log.layout.debug("Successfully loaded \(layout.pages.count) cached pages")
            return (layout.pages, ranges, layout.paragraphIndexMap)
        } catch {
            Log.layout.error("Failed to load pagination cache: \(error.localizedDescription)")
            return nil
        }
    }
    
    func clearCache() {
        cacheQueue.async { [weak self] in
            guard let self = self else { return }
            do {
                let contents = try self.fileManager.contentsOfDirectory(at: self.cacheDirectory, includingPropertiesForKeys: nil)
                for url in contents {
                    try self.fileManager.removeItem(at: url)
                }
            } catch {
                Log.layout.error("Failed to clear cache: \(error.localizedDescription)")
            }
        }
    }
}
