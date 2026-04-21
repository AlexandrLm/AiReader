import Foundation
import os

enum StorageService {
    static var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    
    static var booksDirectory: URL {
        documentsDirectory.appendingPathComponent(AppConfiguration.Storage.booksDirectory)
    }
    
    static var coversDirectory: URL {
        documentsDirectory.appendingPathComponent(AppConfiguration.Storage.coversDirectory)
    }
    
    static var cacheDirectory: URL {
        documentsDirectory.appendingPathComponent("BookCache")
    }
    
    static func bookURL(for fileName: String) -> URL {
        booksDirectory.appendingPathComponent(fileName)
    }
    
    static func coverURL(for fileName: String) -> URL {
        let fileNameWithoutExtension = (fileName as NSString).deletingPathExtension
        return coversDirectory.appendingPathComponent(fileNameWithoutExtension + ".jpg")
    }
    
    static func cachedContentURL(for bookId: UUID) -> URL {
        cacheDirectory.appendingPathComponent("\(bookId.uuidString).json")
    }
    
    static func ensureDirectoriesExist() {
        let dirs = [booksDirectory, coversDirectory, cacheDirectory]
        for dir in dirs {
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            } catch {
                Log.general.error("Failed to create directory at \(dir.path): \(error.localizedDescription)")
            }
        }
    }
}
