import SwiftUI
import RevenueCat
import RevenueCatUI

/// A wrapper view for presenting the RevenueCat paywall with Rune branding
struct RevenueCatPaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(RevenueCatSubscriptionManager.self) private var subscriptionManager
    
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

// MARK: - Preview

#Preview {
    RevenueCatPaywallView()
        .environment(RevenueCatSubscriptionManager.shared)
}
