import Foundation
import UIKit

/// Centralized configuration for app constants.
enum AppConfiguration {
    
    enum Translation {
        nonisolated static let maxBatchChars = 2500
        nonisolated static let bufferThreshold = 40
        nonisolated static let debounceDelay: TimeInterval = 0.3
        nonisolated static let maxRetries = 3
        nonisolated static let minBatchSize = 1
        nonisolated static let maxBatchSize = 20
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
    }
    
    // MARK: - Ads Configuration
    
    enum Ads {
        /// Yandex Ad Unit ID for rewarded ads
        /// From Yandex Partner: partner.yandex.ru
        static let yandexRewardedAdUnitId = "R-M-18467475-1"
        
        /// Energy granted per ad view
        static let energyPerAd: Double = 50
        
        /// Characters that can be translated per 1 energy unit
        static let charsPerEnergy: Double = 300
        
        /// Passive regeneration per hour
        static let passiveRegenRatePerHour: Double = 5
        
        /// Maximum energy from passive regeneration
        static let passiveRegenMax: Double = 50
        
        /// Maximum energy level for free users
        static let maxEnergy: Double = 100
        
        /// Minimum energy to start translation
        static let minEnergyToTranslate: Double = 1
        
        /// Daily bonus base amount
        static let dailyBonusBase: Double = 20
        
        /// Streak bonus per consecutive day
        static let streakBonusPerDay: Double = 5
        
        /// Maximum streak days for bonus calculation
        static let maxStreakDays: Int = 5
        
        /// Bank bonus per 100 energy accumulated (percentage)
        static let bankBonusPercentPerHundred: Double = 1.0
        
        /// Maximum bank bonus percentage
        static let maxBankBonusPercent: Double = 10.0
    }
    
    enum ReaderDefaults {
        static let fontSize: Double = 18
        static let lineSpacing: Double = 6
        static let paragraphSpacing: Double = 16
        static let themeName = "paper"
        static let isPagedMode = false
    }
    
    /// Centralized keys for @AppStorage to avoid hardcoded strings
    enum UserDefaultsKeys {
        static let fontSize = "readerFontSize"
        static let fontDesign = "readerFontDesign"
        static let themeName = "readerThemeName"
        static let lineSpacing = "readerLineSpacing"
        static let paragraphSpacing = "readerParagraphSpacing"
        static let parallelMode = "readerParallelMode"
        static let isPagedMode = "readerModePaged"
        static let translationEnergy = "TranslationEnergy_Current"
        static let lastEnergyUpdate = "TranslationEnergy_LastUpdate"
        static let targetLanguage = "translationTargetLanguage"
    }

    
    enum FileTypes {
        static let supportedExtensions = ["fb2", "epub", "txt"]
        static let unsupportedErrorMessage = "Поддерживаются файлы .fb2, .epub, .txt"
    }
    
    // MARK: - API Configuration
    
    enum API {
        /// Base URL for the translation/license proxy server
        /// Change this to your production URL before release
        nonisolated static let baseURL = "https://a422-119-17-247-123.ngrok-free.app"
        
        /// Landing page URL for corporate access/help
        nonisolated static let landingURL = URL(string: "https://rune-app.com")!
        
        /// Support URL (Telegram bot)
        nonisolated static let supportURL = URL(string: "https://t.me/RuneReader_bot")!
        
        /// Privacy Policy URL (Required for App Store)
        nonisolated static let privacyPolicyURL = URL(string: "https://rune-app.com/privacy")!
        
        /// Terms of Use / EULA URL (Required for App Store)
        nonisolated static let termsURL = URL(string: "https://rune-app.com/terms")!
        
        nonisolated static var translateEndpoint: String { "\(baseURL)/api/v1/translate" }
        nonisolated static var activateEndpoint: String { "\(baseURL)/api/v1/activate" }
        nonisolated static var checkKeyStatusEndpoint: String { "\(baseURL)/api/v1/keys/status" }
        
        /// Default target language for translations
        nonisolated static let defaultTargetLanguage = "ru"
    }
    
    // MARK: - Supported Languages
    
    enum Language: String, CaseIterable, Identifiable {
        case russian = "ru"
        case english = "en"
        case german = "de"
        case french = "fr"
        case spanish = "es"
        case italian = "it"
        case portuguese = "pt"
        case chinese = "zh"
        case japanese = "ja"
        case korean = "ko"
        case ukrainian = "uk"
        case belarusian = "be"
        case polish = "pl"
        case turkish = "tr"
        
        var id: String { rawValue }
        
        var displayName: String {
            switch self {
            case .russian: return "Русский"
            case .english: return "English"
            case .german: return "Deutsch"
            case .french: return "Français"
            case .spanish: return "Español"
            case .italian: return "Italiano"
            case .portuguese: return "Português"
            case .chinese: return "中文"
            case .japanese: return "日本語"
            case .korean: return "한국어"
            case .ukrainian: return "Українська"
            case .belarusian: return "Беларуская"
            case .polish: return "Polski"
            case .turkish: return "Türkçe"
            }
        }
        
        var flag: String {
            switch self {
            case .russian: return "🇷🇺"
            case .english: return "🇬🇧"
            case .german: return "🇩🇪"
            case .french: return "🇫🇷"
            case .spanish: return "🇪🇸"
            case .italian: return "🇮🇹"
            case .portuguese: return "🇵🇹"
            case .chinese: return "🇨🇳"
            case .japanese: return "🇯🇵"
            case .korean: return "🇰🇷"
            case .ukrainian: return "🇺🇦"
            case .belarusian: return "🇧🇾"
            case .polish: return "🇵🇱"
            case .turkish: return "🇹🇷"
            }
        }
    }
}
