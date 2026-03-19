import Foundation
import RevenueCat
import SwiftUI
import Combine
import os

/// Manages all subscription-related functionality using RevenueCat SDK
/// with caching, retry logic, and comprehensive error handling
@MainActor
@Observable
final class RevenueCatSubscriptionManager: NSObject {
    
    // MARK: - Published Properties
    
    /// Current subscription status
    private(set) var isProUser: Bool = false {
        didSet {
            if oldValue != isProUser {
                NotificationCenter.default.post(name: Self.proStatusDidChange, object: nil)
            }
        }
    }
    
    static let proStatusDidChange = Notification.Name("proStatusDidChange")
    
    /// Current customer info from RevenueCat
    private(set) var customerInfo: CustomerInfo?
    
    /// Current offerings for paywall display
    private(set) var offerings: Offerings?
    
    /// Loading state indicator
    private(set) var isLoading: Bool = false
    
    /// Error message for UI display
    private(set) var errorMessage: String?
    
    /// Error category for better UX handling
    private(set) var errorCategory: SubscriptionErrorCategory?
    
    // MARK: - Constants
    
    /// RevenueCat API Key
    private static let apiKey = "test_RMsKaWdmMSMxYXoLvFfKGZEItmi"
    
    /// Entitlement identifier for premium features
    nonisolated static let proEntitlementID = "Rune Pro"

    
    // MARK: - Singleton
    
    static let shared = RevenueCatSubscriptionManager()
    
    private override init() {
        super.init()
        loadCachedStatus()
    }
    
    // MARK: - Configuration
    
    /// Configure RevenueCat SDK - call this in app initialization
    func configure() {
        #if DEBUG
        Purchases.logLevel = .debug
        #else
        Purchases.logLevel = .warn
        #endif
        
        Purchases.configure(withAPIKey: Self.apiKey)
        
        // Set delegate for customer info updates
        Purchases.shared.delegate = self
        
        // Fetch initial customer info
        Task {
            await refreshCustomerInfo()
            await fetchOfferings()
        }
    }
    
    // MARK: - Customer Info
    
    /// Refresh customer info from RevenueCat with retry logic
    @discardableResult
    func refreshCustomerInfo(retryCount: Int = 3) async -> CustomerInfo? {
        isLoading = true
        errorMessage = nil
        errorCategory = nil
        
        var lastError: Error?
        
        for attempt in 0..<retryCount {
            do {
                let info = try await Purchases.shared.customerInfo()
                self.customerInfo = info
                self.isProUser = info.entitlements[Self.proEntitlementID]?.isActive == true
                
                // Cache the status
                cacheSubscriptionStatus(info)
                
                isLoading = false
                return info
            } catch {
                lastError = error
                
                // Exponential backoff: 0.5s, 1s, 2s
                if attempt < retryCount - 1 {
                    let delay = UInt64(pow(2.0, Double(attempt)) * 500_000_000)
                    do {
                        try await Task.sleep(nanoseconds: delay)
                    } catch {
                        Log.network.debug("Retry sleep interrupted: \(error.localizedDescription)")
                    }
                }
            }
        }
        
        // All retries failed
        if let error = lastError {
            handleError(error)
        }
        
        isLoading = false
        return nil
    }
    
    // MARK: - Offerings
    
    /// Fetch available offerings with retry
    func fetchOfferings() async {
        do {
            offerings = try await Purchases.shared.offerings()
        } catch {
            handleError(error)
        }
    }
    
    // MARK: - Purchases
    
    /// Purchase a package
    func purchase(package: Package) async throws -> CustomerInfo {
        isLoading = true
        errorMessage = nil
        errorCategory = nil
        
        do {
            let result = try await Purchases.shared.purchase(package: package)
            self.customerInfo = result.customerInfo
            self.isProUser = result.customerInfo.entitlements[Self.proEntitlementID]?.isActive == true
            
            // Cache the new status
            cacheSubscriptionStatus(result.customerInfo)
            
            isLoading = false
            return result.customerInfo
        } catch {
            isLoading = false
            
            if let purchaseError = error as? RevenueCat.ErrorCode {
                switch purchaseError {
                case .purchaseCancelledError:
                    // User cancelled, don't show error
                    throw error
                default:
                    handleError(error)
                    throw error
                }
            }
            handleError(error)
            throw error
        }
    }
    
    // MARK: - Restore Purchases
    
    /// Restore previous purchases with retry
    func restorePurchases() async throws -> CustomerInfo {
        isLoading = true
        errorMessage = nil
        errorCategory = nil
        
        do {
            let info = try await Purchases.shared.restorePurchases()
            self.customerInfo = info
            self.isProUser = info.entitlements[Self.proEntitlementID]?.isActive == true
            
            // Cache the status
            cacheSubscriptionStatus(info)
            
            isLoading = false
            return info
        } catch {
            handleError(error)
            isLoading = false
            throw error
        }
    }
    
    // MARK: - User Identification
    
    /// Log in a user with their app user ID
    func logIn(userID: String) async throws {
        let (info, _) = try await Purchases.shared.logIn(userID)
        self.customerInfo = info
        self.isProUser = info.entitlements[Self.proEntitlementID]?.isActive == true
        cacheSubscriptionStatus(info)
    }
    
    /// Log out the current user
    func logOut() async throws {
        let info = try await Purchases.shared.logOut()
        self.customerInfo = info
        self.isProUser = info.entitlements[Self.proEntitlementID]?.isActive == true
        clearCache()
    }
    
    // MARK: - Entitlement Checking
    
    /// Check if user has access to a specific entitlement
    func hasEntitlement(_ identifier: String) -> Bool {
        return customerInfo?.entitlements[identifier]?.isActive == true
    }
    
    /// Check if user is a pro subscriber
    var isPro: Bool {
        return isProUser
    }
    
    // MARK: - Subscription Details
    
    /// Get the active subscription expiration date
    var subscriptionExpirationDate: Date? {
        return customerInfo?.entitlements[Self.proEntitlementID]?.expirationDate
    }
    
    /// Get the product identifier of the active subscription
    var activeSubscriptionProductID: String? {
        return customerInfo?.entitlements[Self.proEntitlementID]?.productIdentifier
    }
    
    /// Check if subscription will renew
    var willRenew: Bool {
        return customerInfo?.entitlements[Self.proEntitlementID]?.willRenew == true
    }
    
    /// Days until subscription expires (nil if no subscription)
    var daysUntilExpiration: Int? {
        guard let expirationDate = subscriptionExpirationDate else { return nil }
        let days = Calendar.current.dateComponents([.day], from: Date(), to: expirationDate).day
        return max(0, days ?? 0)
    }
    
    /// Check if subscription is expiring soon (within 7 days)
    var isSubscriptionExpiringSoon: Bool {
        guard let days = daysUntilExpiration else { return false }
        return days <= 7 && !willRenew
    }
    
    /// Human-readable subscription type name
    var subscriptionTypeDisplayName: String? {
        guard let productId = activeSubscriptionProductID else { return nil }
        
        // 1. Try to find the package in current offerings to get the exact type
        if let offerings = offerings,
           let package = offerings.current?.availablePackages.first(where: { $0.storeProduct.productIdentifier == productId }) {
            switch package.packageType {
            case .monthly: return "Ежемесячная"
            case .annual: return "Годовая"
            case .weekly: return "Еженедельная"
            case .lifetime: return "Навсегда"
            case .sixMonth: return "6 месяцев"
            case .threeMonth: return "3 месяца"
            case .twoMonth: return "2 месяца"
            default: break
            }
        }
        
        // 2. Fallback to string matching
        let lowerId = productId.lowercased()
        if lowerId.contains("month") {
            return "Ежемесячная"
        } else if lowerId.contains("year") || lowerId.contains("annual") {
            return "Годовая"
        } else if lowerId.contains("week") {
            return "Еженедельная"
        } else if lowerId.contains("life") {
            return "Навсегда"
        }
        
        return "Pro"
    }
    
    /// Smart renewal message handling "Today", "Tomorrow" and days count
    var smartRenewalMessage: String? {
        guard let expirationDate = subscriptionExpirationDate else { return nil }
        
        let calendar = Calendar.current
        if calendar.isDateInToday(expirationDate) {
            return willRenew ? "Продлится сегодня" : "Истекает сегодня"
        } else if calendar.isDateInTomorrow(expirationDate) {
            return willRenew ? "Продлится завтра" : "Истекает завтра"
        } else {
            let days = max(2, daysUntilExpiration ?? 0)
            return willRenew ? "Продлится через \(days) дн." : "Истекает через \(days) дн."
        }
    }
    
    /// URL to manage subscriptions in the App Store
    var managementURL: URL {
        return URL(string: "https://apps.apple.com/account/subscriptions")!
    }
    
    // MARK: - Proxy Authentication
    
    /// Get the RevenueCat app user ID for proxy authentication
    var appUserID: String {
        return Purchases.shared.appUserID
    }
    
    /// A unique device identifier for analytics and proxy requests
    var deviceId: String {
        if let stored = UserSettingsService.shared.deviceId {
            return stored
        }
        let newId = UUID().uuidString
        UserSettingsService.shared.deviceId = newId
        return newId
    }
    
    // MARK: - Caching
    
    /// Load cached subscription status for offline access
    private func loadCachedStatus() {
        self.isProUser = UserSettingsService.shared.isProUser
    }
    
    /// Cache subscription status to UserDefaults
    private func cacheSubscriptionStatus(_ info: CustomerInfo) {
        let entitlement = info.entitlements[Self.proEntitlementID]
        
        UserSettingsService.shared.isProUser = entitlement?.isActive == true
        UserSettingsService.shared.subscriptionExpirationDate = entitlement?.expirationDate?.timeIntervalSince1970
        UserSettingsService.shared.subscriptionWillRenew = entitlement?.willRenew == true
        UserSettingsService.shared.subscriptionProductID = entitlement?.productIdentifier
        UserSettingsService.shared.subscriptionLastSync = Date().timeIntervalSince1970
    }
    
    /// Clear cached subscription data
    private func clearCache() {
        UserSettingsService.shared.isProUser = false
        UserSettingsService.shared.subscriptionExpirationDate = nil
        UserSettingsService.shared.subscriptionWillRenew = false
        UserSettingsService.shared.subscriptionProductID = nil
        UserSettingsService.shared.subscriptionLastSync = 0
    }
    
    // MARK: - Error Handling
    
    /// Handle and categorize errors for better UX
    private func handleError(_ error: Error) {
        // Determine error category
        if let nsError = error as NSError? {
            switch nsError.domain {
            case NSURLErrorDomain:
                errorCategory = .network
                errorMessage = String(localized: "Проверьте подключение к интернету")
            case "RevenueCat.ErrorCode":
                switch nsError.code {
                case 1: // NetworkError
                    errorCategory = .network
                    errorMessage = String(localized: "Ошибка сети. Попробуйте позже")
                case 2: // InvalidCredentialsError
                    errorCategory = .configuration
                    errorMessage = String(localized: "Ошибка конфигурации")
                case 3: // UnexpectedBackendResponseError
                    errorCategory = .server
                    errorMessage = String(localized: "Ошибка сервера. Попробуйте позже")
                default:
                    errorCategory = .unknown
                    errorMessage = error.localizedDescription
                }
            default:
                errorCategory = .unknown
                errorMessage = error.localizedDescription
            }
        } else {
            errorCategory = .unknown
            errorMessage = error.localizedDescription
        }
        
        #if DEBUG
        Log.error("🔴 RevenueCat Error: \(error)", category: Log.network)
        #endif
    }
}

// MARK: - Error Category

enum SubscriptionErrorCategory {
    case network
    case payment
    case server
    case configuration
    case unknown
    
    var icon: String {
        switch self {
        case .network: return "wifi.slash"
        case .payment: return "creditcard.trianglebadge.exclamationmark"
        case .server: return "server.rack"
        case .configuration: return "gearshape.2"
        case .unknown: return "exclamationmark.triangle"
        }
    }
    
    var title: String {
        switch self {
        case .network: return "Нет соединения"
        case .payment: return "Ошибка оплаты"
        case .server: return "Ошибка сервера"
        case .configuration: return "Ошибка настройки"
        case .unknown: return "Произошла ошибка"
        }
    }
}

// MARK: - PurchasesDelegate

extension RevenueCatSubscriptionManager: PurchasesDelegate {
    nonisolated func purchases(_ purchases: Purchases, receivedUpdated customerInfo: CustomerInfo) {
        Task { @MainActor in
            self.customerInfo = customerInfo
            self.isProUser = customerInfo.entitlements[Self.proEntitlementID]?.isActive == true
            self.cacheSubscriptionStatus(customerInfo)
        }
    }
}
