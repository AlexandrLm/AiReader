import Foundation
import Combine

/// A property wrapper to encapsulate UserDefaults read/write access and provide a clean API.
@propertyWrapper
public struct UserDefault<Value> {
    let key: String
    let defaultValue: Value
    var container: UserDefaults = .standard

    public var wrappedValue: Value {
        get {
            return container.object(forKey: key) as? Value ?? defaultValue
        }
        set {
            if let optional = newValue as? AnyOptional, optional.isNil {
                container.removeObject(forKey: key)
            } else {
                container.set(newValue, forKey: key)
            }
        }
    }
}

/// Helper protocol to check if an Optional is nil
private protocol AnyOptional {
    var isNil: Bool { get }
}

extension Optional: AnyOptional {
    var isNil: Bool { self == nil }
}

/// A centralized service for user settings to avoid scattering String keys around the app.
public class UserSettingsService {
    public static let shared = UserSettingsService()
    
    // MARK: - Reader Settings
    @UserDefault(key: AppConfiguration.UserDefaultsKeys.fontSize, defaultValue: AppConfiguration.ReaderDefaults.fontSize)
    public var fontSize: Double
    
    @UserDefault(key: AppConfiguration.UserDefaultsKeys.fontDesign, defaultValue: "newYork")
    public var fontDesignRaw: String
    
    @UserDefault(key: AppConfiguration.UserDefaultsKeys.themeName, defaultValue: AppConfiguration.ReaderDefaults.themeName)
    public var themeName: String
    
    @UserDefault(key: AppConfiguration.UserDefaultsKeys.lineSpacing, defaultValue: AppConfiguration.ReaderDefaults.lineSpacing)
    public var lineSpacing: Double
    
    @UserDefault(key: AppConfiguration.UserDefaultsKeys.paragraphSpacing, defaultValue: AppConfiguration.ReaderDefaults.paragraphSpacing)
    public var paragraphSpacing: Double
    
    @UserDefault(key: AppConfiguration.UserDefaultsKeys.parallelMode, defaultValue: false)
    public var parallelMode: Bool
    
    @UserDefault(key: AppConfiguration.UserDefaultsKeys.isPagedMode, defaultValue: AppConfiguration.ReaderDefaults.isPagedMode)
    public var isPagedMode: Bool
    
    // MARK: - Translation Settings
    @UserDefault(key: AppConfiguration.UserDefaultsKeys.targetLanguage, defaultValue: AppConfiguration.API.defaultTargetLanguage)
    public var targetLanguage: String
    
    @UserDefault(key: "translationDisplayMode", defaultValue: "replace")
    public var translationDisplayModeRaw: String
    
    @UserDefault(key: "preferredTranslationDisplayMode", defaultValue: "replace")
    public var preferredTranslationDisplayModeRaw: String
    
    // MARK: - App Identity
    @UserDefault(key: "AiReaderDeviceId", defaultValue: nil)
    public var deviceId: String?
    
    // MARK: - Energy Settings
    @UserDefault(key: "TranslationEnergy_Current", defaultValue: nil)
    public var currentEnergy: Double?
    
    @UserDefault(key: "TranslationEnergy_LastRegenTime", defaultValue: 0)
    public var lastRegenTime: Double
    
    @UserDefault(key: "TranslationEnergy_TotalAdsWatched", defaultValue: 0)
    public var totalAdsWatched: Int
    
    @UserDefault(key: "TranslationEnergy_LastDailyBonusDate", defaultValue: 0)
    public var lastDailyBonusDate: Double
    
    @UserDefault(key: "TranslationEnergy_CurrentStreak", defaultValue: 0)
    public var currentStreak: Int
    
    @UserDefault(key: "TranslationEnergy_TotalChars", defaultValue: 0)
    public var totalCharsTranslated: Int
    
    @UserDefault(key: "TranslationEnergy_Bank", defaultValue: 0)
    public var energyBank: Double
    
    // MARK: - Subscription Settings
    @UserDefault(key: "RevenueCat_IsProUser", defaultValue: false)
    public var isProUser: Bool
    
    @UserDefault(key: "RevenueCat_ExpirationDate", defaultValue: nil)
    public var subscriptionExpirationDate: Double?
    
    @UserDefault(key: "RevenueCat_WillRenew", defaultValue: false)
    public var subscriptionWillRenew: Bool
    
    @UserDefault(key: "RevenueCat_ProductID", defaultValue: nil)
    public var subscriptionProductID: String?
    
    @UserDefault(key: "RevenueCat_LastSync", defaultValue: 0)
    public var subscriptionLastSync: Double
}
