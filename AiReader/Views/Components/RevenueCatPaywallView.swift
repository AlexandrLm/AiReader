import SwiftUI
import RevenueCat
import RevenueCatUI

/// A wrapper view for presenting the RevenueCat paywall with Rune branding
struct RevenueCatPaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var subscriptionManager: RevenueCatSubscriptionManager
    
    /// Callback when purchase is completed successfully
    var onPurchaseCompleted: ((CustomerInfo) -> Void)?
    
    /// Callback when restore is completed
    var onRestoreCompleted: ((CustomerInfo) -> Void)?
    
    var body: some View {
        PaywallView()
            .onPurchaseCompleted { customerInfo in
                onPurchaseCompleted?(customerInfo)
                if customerInfo.entitlements[RevenueCatSubscriptionManager.proEntitlementID]?.isActive == true {
                    dismiss()
                }
            }
            .onRestoreCompleted { customerInfo in
                onRestoreCompleted?(customerInfo)
                if customerInfo.entitlements[RevenueCatSubscriptionManager.proEntitlementID]?.isActive == true {
                    dismiss()
                }
            }
    }
}

// MARK: - View Modifier for RevenueCat Paywall Presentation

struct RevenueCatPaywallPresentationModifier: ViewModifier {
    @Binding var isPresented: Bool
    var onPurchaseCompleted: ((CustomerInfo) -> Void)?
    var onRestoreCompleted: ((CustomerInfo) -> Void)?
    
    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $isPresented) {
                RevenueCatPaywallView(
                    onPurchaseCompleted: onPurchaseCompleted,
                    onRestoreCompleted: onRestoreCompleted
                )
            }
    }
}

extension View {
    /// Present a RevenueCat paywall sheet
    func revenueCatPaywallSheet(
        isPresented: Binding<Bool>,
        onPurchaseCompleted: ((CustomerInfo) -> Void)? = nil,
        onRestoreCompleted: ((CustomerInfo) -> Void)? = nil
    ) -> some View {
        modifier(RevenueCatPaywallPresentationModifier(
            isPresented: isPresented,
            onPurchaseCompleted: onPurchaseCompleted,
            onRestoreCompleted: onRestoreCompleted
        ))
    }
}

// MARK: - Entitlement-Based Paywall Modifier

/// Modifier to automatically show paywall if user doesn't have the required entitlement
struct EntitlementPaywallModifier: ViewModifier {
    let entitlementID: String
    var onPurchaseCompleted: ((CustomerInfo) -> Void)?
    var onRestoreCompleted: ((CustomerInfo) -> Void)?
    
    func body(content: Content) -> some View {
        content
            .presentPaywallIfNeeded(
                requiredEntitlementIdentifier: entitlementID,
                purchaseCompleted: { customerInfo in
                    onPurchaseCompleted?(customerInfo)
                },
                restoreCompleted: { customerInfo in
                    onRestoreCompleted?(customerInfo)
                }
            )
    }
}

extension View {
    /// Present paywall if user doesn't have the specified entitlement
    func requiresEntitlement(
        _ entitlementID: String = RevenueCatSubscriptionManager.proEntitlementID,
        onPurchaseCompleted: ((CustomerInfo) -> Void)? = nil,
        onRestoreCompleted: ((CustomerInfo) -> Void)? = nil
    ) -> some View {
        modifier(EntitlementPaywallModifier(
            entitlementID: entitlementID,
            onPurchaseCompleted: onPurchaseCompleted,
            onRestoreCompleted: onRestoreCompleted
        ))
    }
}

// MARK: - Premium Feature Gate

/// View that gates content behind a subscription
struct PremiumGate<Content: View, LockedContent: View>: View {
    @EnvironmentObject private var subscriptionManager: RevenueCatSubscriptionManager
    
    let content: () -> Content
    let lockedContent: () -> LockedContent
    
    init(
        @ViewBuilder content: @escaping () -> Content,
        @ViewBuilder lockedContent: @escaping () -> LockedContent
    ) {
        self.content = content
        self.lockedContent = lockedContent
    }
    
    var body: some View {
        if subscriptionManager.isPro {
            content()
        } else {
            lockedContent()
        }
    }
}

extension PremiumGate where LockedContent == EmptyView {
    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
        self.lockedContent = { EmptyView() }
    }
}

// MARK: - Preview

#Preview {
    RevenueCatPaywallView()
        .environmentObject(RevenueCatSubscriptionManager.shared)
}
