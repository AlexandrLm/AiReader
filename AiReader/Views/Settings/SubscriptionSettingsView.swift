import SwiftUI
import RevenueCat
import RevenueCatUI

/// Settings view for managing subscriptions with Customer Center integration
struct SubscriptionSettingsView: View {
    @EnvironmentObject private var subscriptionManager: RevenueCatSubscriptionManager
    @Environment(\.dismiss) private var dismiss
    
    @State private var showPaywall = false
    @State private var showCustomerCenter = false
    @State private var showRestoreAlert = false
    @State private var restoreMessage = ""
    
    var body: some View {
        List {
            // MARK: - Subscription Status Section
            Section {
                subscriptionStatusView
            } header: {
                Text("Статус подписки")
            }
            
            // MARK: - Actions Section
            Section {
                if !subscriptionManager.isPro {
                    upgradeButton
                }
                
                restorePurchasesButton
                
                if subscriptionManager.isPro {
                    manageSubscriptionButton
                }
            } header: {
                Text("Действия")
            }
            
            // MARK: - Features Section
            Section {
                featureRow(icon: "book.fill", title: "Безлимитные книги", description: "Добавляйте столько книг, сколько хотите")
                featureRow(icon: "translate", title: "Безлимитные переводы", description: "Переводите любой текст без ограничений")
                featureRow(icon: "sparkles", title: "AI функции", description: "Доступ ко всем AI-функциям")
                featureRow(icon: "icloud.fill", title: "Облачная синхронизация", description: "Синхронизация библиотеки между устройствами")
            } header: {
                Text("Возможности Rune Pro")
            }
        }
        .navigationTitle("Подписка")
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if subscriptionManager.isLoading {
                ProgressView()
                    .scaleEffect(1.5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.3))
            }
        }
        .revenueCatPaywallSheet(isPresented: $showPaywall) { customerInfo in
            // Purchase completed
            print("Purchase completed: \(customerInfo.entitlements)")
        } onRestoreCompleted: { customerInfo in
            // Restore completed from paywall
            print("Restored: \(customerInfo.entitlements)")
        }
        .sheet(isPresented: $showCustomerCenter) {
            CustomerCenterView()
                .onCustomerCenterRestoreCompleted { customerInfo in
                    print("Restore completed: \(customerInfo.entitlements)")
                }
                .onCustomerCenterFeedbackSurveyCompleted { optionId in
                    print("Feedback survey completed: \(optionId)")
                }
        }
        .alert("Восстановление покупок", isPresented: $showRestoreAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(restoreMessage)
        }
    }
    
    // MARK: - Subscription Status View
    
    @ViewBuilder
    private var subscriptionStatusView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(subscriptionManager.isPro ? "Rune Pro" : "Бесплатный план")
                        .font(.headline)
                    
                    if subscriptionManager.isPro {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                    }
                }
                
                if subscriptionManager.isPro {
                    if let expirationDate = subscriptionManager.subscriptionExpirationDate {
                        Text(subscriptionManager.willRenew ? "Продлится \(expirationDate.formatted(date: .abbreviated, time: .omitted))" : "Истекает \(expirationDate.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("Обновитесь, чтобы разблокировать все функции")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            
            Spacer()
            
            Image(systemName: subscriptionManager.isPro ? "crown.fill" : "crown")
                .font(.title)
                .foregroundStyle(subscriptionManager.isPro ? .yellow : .secondary)
        }
        .padding(.vertical, 4)
    }
    
    // MARK: - Action Buttons
    
    private var upgradeButton: some View {
        Button {
            showPaywall = true
        } label: {
            HStack {
                Image(systemName: "star.fill")
                    .foregroundStyle(.yellow)
                Text("Перейти на Pro")
                    .fontWeight(.semibold)
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.secondary)
            }
        }
    }
    
    private var restorePurchasesButton: some View {
        Button {
            Task {
                await restorePurchases()
            }
        } label: {
            HStack {
                Image(systemName: "arrow.clockwise")
                Text("Восстановить покупки")
                Spacer()
            }
        }
    }
    
    private var manageSubscriptionButton: some View {
        Button {
            showCustomerCenter = true
        } label: {
            HStack {
                Image(systemName: "gear")
                Text("Управление подпиской")
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.secondary)
            }
        }
    }
    
    // MARK: - Feature Row
    
    private func featureRow(icon: String, title: String, description: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.blue)
                .frame(width: 30)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
    
    // MARK: - Actions
    
    private func restorePurchases() async {
        do {
            let customerInfo = try await subscriptionManager.restorePurchases()
            if customerInfo.entitlements[RevenueCatSubscriptionManager.proEntitlementID]?.isActive == true {
                restoreMessage = "Подписка Rune Pro успешно восстановлена!"
            } else {
                restoreMessage = "Предыдущие покупки не найдены."
            }
            showRestoreAlert = true
        } catch {
            restoreMessage = "Не удалось восстановить покупки: \(error.localizedDescription)"
            showRestoreAlert = true
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        SubscriptionSettingsView()
            .environmentObject(RevenueCatSubscriptionManager.shared)
    }
}
