import Foundation
import SwiftUI
import Combine
import RevenueCat

class SubscriptionManager: NSObject, ObservableObject {
    static let shared = SubscriptionManager()
    
    @Published var isPremium: Bool = false
    @Published var offerings: Offerings?
    
    private override init() {
        super.init()
    }
    
    func configure() {
        // Replace with your actual RevenueCat Public API Key
        Purchases.configure(withAPIKey: "goog_wByrCidgVOfpGAnrGZfXFidSWhc")
        
        // Check current subscription status
        refreshSubscriptionStatus()
    }
    
    func refreshSubscriptionStatus() {
        Purchases.shared.getCustomerInfo { [weak self] (customerInfo, error) in
            DispatchQueue.main.async {
                // Adjust "premium" to match your Entitlement ID in RevenueCat dashboard
                self?.isPremium = customerInfo?.entitlements["premium"]?.isActive == true
            }
        }
    }
    
    func fetchOfferings() {
        Purchases.shared.getOfferings { [weak self] (offerings, error) in
            DispatchQueue.main.async {
                self?.offerings = offerings
            }
        }
    }
    
    func purchase(package: Package) async throws -> Bool {
        let result = try await Purchases.shared.purchase(package: package)
        if !result.userCancelled {
            self.refreshSubscriptionStatus()
            return true
        }
        return false
    }
    
    func restorePurchases() async throws {
        _ = try await Purchases.shared.restorePurchases()
        self.refreshSubscriptionStatus()
    }
}
