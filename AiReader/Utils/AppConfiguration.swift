//
//  AppConfiguration.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/11.
//

import Foundation
import UIKit

/// Centralized configuration for all app constants.
/// Replaces magic numbers scattered throughout the codebase.
enum AppConfiguration {
    
    // MARK: - Translation Settings
    enum Translation {
        /// Maximum characters per translation batch
        static let maxBatchChars = 2500
        
        /// Number of paragraphs to keep translated ahead of current position
        static let bufferThreshold = 40
        
        /// Debounce delay for scroll-triggered translations (seconds)
        static let debounceDelay: TimeInterval = 0.3
        
        /// Maximum retry attempts for API calls
        static let maxRetries = 3
        
        /// Minimum paragraphs in a translation batch
        static let minBatchSize = 1
        
        /// Maximum paragraphs in a translation batch
        static let maxBatchSize = 20
        
        /// Default translation model ID
        static let defaultModelId = "xiaomi/mimo-v2-flash:free"
    }
    
    // MARK: - UI Configuration
    enum UI {
        /// Cover image thumbnail width for memory optimization
        static let coverThumbnailWidth: CGFloat = 200
        
        /// Maximum covers in memory cache
        static let coverCacheLimit = 50
        
        /// Debounce delay for settings changes (seconds)
        static let settingsDebounceDelay: TimeInterval = 0.3
        
        /// Skeleton loader line count for loading state
        static let skeletonLineCount = 12
        
        /// Skeleton loader line count for pagination calculation state
        static let skeletonPaginationLineCount = 8
        
        /// Toast notification auto-hide duration (seconds)
        static let toastDuration: TimeInterval = 3.0
        
        /// Horizontal padding for reader content
        static let readerHorizontalPadding: CGFloat = 20
        
        /// Vertical padding for reader content
        static let readerVerticalPadding: CGFloat = 20
    }
    
    // MARK: - Performance
    enum Performance {
        /// Progress save debounce delay (seconds)
        static let progressSaveDelay: TimeInterval = 1.0
        
        /// Number of covers to preload at once
        static let coverPreloadLimit = 20
        
        /// Background task priority for parsing
        static let backgroundPriority: TaskPriority = .userInitiated
        
        /// Reader controls hide/show animation duration
        static let controlsAnimationDuration: TimeInterval = 0.2
    }
    
    // MARK: - Storage
    enum Storage {
        /// Books directory name within Documents
        static let booksDirectory = "Books"
        
        /// Covers directory name within Documents
        static let coversDirectory = "Covers"
        
        /// Keychain service name for secure storage
        static let keychainService = "ai-reader-settings"
        
        /// API key account name in Keychain
        static let apiKeyAccount = "openRouterApiKey"
    }
    
    // MARK: - Reader Defaults
    enum ReaderDefaults {
        /// Default font size
        static let fontSize: Double = 18
        
        /// Default line spacing
        static let lineSpacing: Double = 6
        
        /// Default paragraph spacing
        static let paragraphSpacing: Double = 16
        
        /// Default theme name
        static let themeName = "paper"
        
        /// Default paged mode setting
        static let isPagedMode = true
    }
    
    // MARK: - Supported File Types
    enum FileTypes {
        /// Supported book file extensions
        static let supportedExtensions = ["fb2", "epub", "txt"]
        
        /// Error message for unsupported files
        static let unsupportedErrorMessage = "Поддерживаются файлы .fb2, .epub, .txt"
    }
}
