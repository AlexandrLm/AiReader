import Foundation
import UIKit

/// Centralized configuration for app constants.
enum AppConfiguration {
    
    enum Translation {
        static let maxBatchChars = 2500
        static let bufferThreshold = 40
        static let debounceDelay: TimeInterval = 0.3
        static let maxRetries = 3
        static let minBatchSize = 1
        static let maxBatchSize = 20
        static let defaultModelId = "xiaomi/mimo-v2-flash:free"
    }
    
    enum UI {
        /// Thumbnail width for memory optimization
        static let coverThumbnailWidth: CGFloat = 200
        static let coverCacheLimit = 50
        static let settingsDebounceDelay: TimeInterval = 0.3
        static let skeletonLineCount = 12
        static let skeletonPaginationLineCount = 8
        static let toastDuration: TimeInterval = 3.0
        static let readerHorizontalPadding: CGFloat = 20
        static let readerVerticalPadding: CGFloat = 20
    }
    
    enum Performance {
        static let progressSaveDelay: TimeInterval = 1.0
        static let coverPreloadLimit = 20
        static let backgroundPriority: TaskPriority = .userInitiated
        static let controlsAnimationDuration: TimeInterval = 0.2
    }
    
    enum Storage {
        static let booksDirectory = "Books"
        static let coversDirectory = "Covers"
        static let keychainService = "ai-reader-settings"
        static let apiKeyAccount = "openRouterApiKey"
    }
    
    enum ReaderDefaults {
        static let fontSize: Double = 18
        static let lineSpacing: Double = 6
        static let paragraphSpacing: Double = 16
        static let themeName = "paper"
        static let isPagedMode = true
    }
    
    enum FileTypes {
        static let supportedExtensions = ["fb2", "epub", "txt"]
        static let unsupportedErrorMessage = "Поддерживаются файлы .fb2, .epub, .txt"
    }
}
