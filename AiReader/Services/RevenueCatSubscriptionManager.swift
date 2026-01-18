import Foundation
import RevenueCat
import SwiftUI
import Combine

/// Manages all subscription-related functionality using RevenueCat SDK
@MainActor
final class RevenueCatSubscriptionManager: NSObject, ObservableObject {
    
    // MARK: - Published Properties
    
    /// Current subscription status
    @Published private(set) var isProUser: Bool = false
    
    /// Current customer info from RevenueCat
    @Published private(set) var customerInfo: CustomerInfo?
    
    /// Current offerings for paywall display
    @Published private(set) var offerings: Offerings?
    
    /// Loading state indicator
    @Published private(set) var isLoading: Bool = false
    
    /// Error message for UI display
    @Published private(set) var errorMessage: String?
    
    // MARK: - Constants
    
    /// RevenueCat API Key
    private static let apiKey = "test_RMsKaWdmMSMxYXoLvFfKGZEItmi"
    
    /// Entitlement identifier for premium features
    /// Verify this matches exactly what is in your RevenueCat Dashboard
    static let proEntitlementID = "Rune Pro"
    
    /// Product identifiers
    enum ProductID {
        static let monthly = "monthly"
        static let yearly = "yearly"
    }
    
    // MARK: - Singleton
    
    static let shared = RevenueCatSubscriptionManager()
    
    private override init() {
        super.init()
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
    
    /// Refresh customer info from RevenueCat
    @discardableResult
    func refreshCustomerInfo() async -> CustomerInfo? {
        isLoading = true
        errorMessage = nil
        
        do {
            let info = try await Purchases.shared.customerInfo()
            self.customerInfo = info
            self.isProUser = info.entitlements[Self.proEntitlementID]?.isActive == true
            isLoading = false
            return info
        } catch {
            self.errorMessage = error.localizedDescription
            isLoading = false
            return nil
        }
    }
    
    // MARK: - Offerings
    
    /// Fetch available offerings
    func fetchOfferings() async {
        do {
            offerings = try await Purchases.shared.offerings()
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }
    
    // MARK: - Purchases
    
    /// Purchase a package
    func purchase(package: Package) async throws -> CustomerInfo {
        isLoading = true
        errorMessage = nil
        
        do {
            let result = try await Purchases.shared.purchase(package: package)
            self.customerInfo = result.customerInfo
            self.isProUser = result.customerInfo.entitlements[Self.proEntitlementID]?.isActive == true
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
                    self.errorMessage = error.localizedDescription
                    throw error
                }
            }
            self.errorMessage = error.localizedDescription
            throw error
        }
    }
    
    // MARK: - Restore Purchases
    
    /// Restore previous purchases
    func restorePurchases() async throws -> CustomerInfo {
        isLoading = true
        errorMessage = nil
        
        do {
            let info = try await Purchases.shared.restorePurchases()
            self.customerInfo = info
            self.isProUser = info.entitlements[Self.proEntitlementID]?.isActive == true
            isLoading = false
            return info
        } catch {
            self.errorMessage = error.localizedDescription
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
    }
    
    /// Log out the current user
    func logOut() async throws {
        let info = try await Purchases.shared.logOut()
        self.customerInfo = info
        self.isProUser = info.entitlements[Self.proEntitlementID]?.isActive == true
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
    
    // MARK: - Proxy Authentication
    
    /// Get the RevenueCat app user ID for proxy authentication
    var appUserID: String {
        return Purchases.shared.appUserID
    }
    
    /// A unique device identifier for analytics and proxy requests
    var deviceId: String {
        if let stored = UserDefaults.standard.string(forKey: "AiReaderDeviceId") {
            return stored
        }
        let newId = UUID().uuidString
        UserDefaults.standard.set(newId, forKey: "AiReaderDeviceId")
        return newId
    }
}

// MARK: - PurchasesDelegate

extension RevenueCatSubscriptionManager: PurchasesDelegate {
    nonisolated func purchases(_ purchases: Purchases, receivedUpdated customerInfo: CustomerInfo) {
        Task { @MainActor in
            self.customerInfo = customerInfo
            self.isProUser = customerInfo.entitlements[Self.proEntitlementID]?.isActive == true
        }
    }
}
