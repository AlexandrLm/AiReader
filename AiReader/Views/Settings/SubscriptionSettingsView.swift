import SwiftUI
import RevenueCat
import RevenueCatUI

/// Premium Subscription Settings View with beautiful animations and glassmorphism
struct SubscriptionSettingsView: View {
    @EnvironmentObject private var subscriptionManager: RevenueCatSubscriptionManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    
    // Sheet states
    @State private var showPaywall = false
    @State private var showRestoreAlert = false
    @State private var restoreMessage = ""
    @State private var showConfetti = false
    
    var body: some View {
        ZStack {
            // Animated background
            backgroundView
            
            ScrollView {
                VStack(spacing: 28) {
                    // Hero Header
                    heroHeader
                    
                    // Status Section
                    LiquidGlassGroup(title: "Ваш статус") {
                        statusCard
                    }
                    
                    // Features Section
                    LiquidGlassGroup(title: "Возможности Pro") {
                        featuresGrid
                    }
                    
                    if !subscriptionManager.isPro {
                        // Upgrade Button
                        upgradeButton
                    }
                    
                    // Action Buttons
                    HStack(spacing: 12) {
                        secondaryButtons
                    }
                    
                    // Footer
                    footerSection
                }
                .padding(.horizontal)
                .padding(.top, 20)
                .padding(.bottom, 40)
            }
            
            // Loading overlay
            if subscriptionManager.isLoading {
                loadingOverlay
            }
            
            // Confetti celebration
            if showConfetti {
                ConfettiView()
                    .allowsHitTesting(false)
            }
        }
        .navigationTitle("Rune Pro")
        .navigationBarTitleDisplayMode(.inline)
        .revenueCatPaywallSheet(isPresented: $showPaywall) { customerInfo in
            if customerInfo.entitlements[RevenueCatSubscriptionManager.proEntitlementID]?.isActive == true {
                triggerConfetti()
            }
        } onRestoreCompleted: { customerInfo in
            if customerInfo.entitlements[RevenueCatSubscriptionManager.proEntitlementID]?.isActive == true {
                triggerConfetti()
            }
        }
        .alert("Восстановление покупок", isPresented: $showRestoreAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(restoreMessage)
        }
        .preferredColorScheme(.dark)
    }
    
    // MARK: - Background
    
    private var backgroundView: some View {
        Color.black
            .ignoresSafeArea()
    }
    
    // MARK: - Hero Header
    
    private var heroHeader: some View {
        VStack(spacing: 24) {
            // Refined Crown
            ZStack {
                Image(systemName: "crown.fill")
                    .font(.system(size: 80))
                    .foregroundStyle(
                        subscriptionManager.isPro
                            ? LinearGradient(
                                colors: [.yellow, .orange],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            : LinearGradient(
                                colors: [.secondary.opacity(0.3), .secondary.opacity(0.1)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                    )
                    .shadow(color: subscriptionManager.isPro ? .yellow.opacity(0.3) : .clear, radius: 20)
            }
            .padding(.top, 20)
            
            VStack(spacing: 8) {
                Text(subscriptionManager.isPro ? "Rune Pro Активен" : "Разблокируйте Rune Pro")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                
                Text(subscriptionManager.isPro
                     ? "Спасибо, что помогаете нам расти! ✨"
                     : "Читайте без границ с лучшими AI моделями")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.bottom, 10)
    }
    
    // MARK: - Status Card
    
    private var statusCard: some View {
        SettingsRow(
            icon: subscriptionManager.isPro ? "checkmark.seal.fill" : "person.fill",
            iconColor: subscriptionManager.isPro ? .green : .secondary,
            title: subscriptionManager.isPro ? "Подписка активна" : "Бесплатный план",
            subtitle: statusSubtitle
        )
    }
    
    private var statusSubtitle: String {
        if subscriptionManager.isPro {
            return subscriptionManager.smartRenewalMessage ?? "Все функции доступны"
        } else {
            return "Смотрите рекламу для энергии"
        }
    }
    
    // MARK: - Action Buttons
    
    private var upgradeButton: some View {
        Button {
            Haptics.medium()
            showPaywall = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.headline)
                Text("Разблокировать всё")
                    .font(.headline)
                    .fontWeight(.bold)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.blue.gradient)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.white.opacity(0.2), lineWidth: 1)
            )
            .shadow(color: .blue.opacity(0.3), radius: 15, y: 8)
        }
        .padding(.top, 8)
    }

    private var secondaryButtons: some View {
        Group {
            SecondaryActionButton(
                icon: "arrow.clockwise",
                title: "Восстановить"
            ) {
                Haptics.light()
                Task { await restorePurchases() }
            }
            
            if subscriptionManager.isPro {
                SecondaryActionButton(
                    icon: "gear",
                    title: "Управление"
                ) {
                    Haptics.light()
                    UIApplication.shared.open(subscriptionManager.managementURL)
                }
            }
        }
    }
    
    // MARK: - Features Section
    
    private var featuresGrid: some View {
        VStack(spacing: 0) {
            SettingsRow(
                icon: "infinity",
                iconColor: .orange,
                title: "Без лимитов",
                subtitle: "Неограниченная энергия и чтение"
            )
            
            Divider()
                .padding(.leading, 64)
            
            SettingsRow(
                icon: "brain.head.profile",
                iconColor: .purple,
                title: "Премиум AI",
                subtitle: "Лучшие модели для перевода"
            )
            
            Divider()
                .padding(.leading, 64)
            
            SettingsRow(
                icon: "play.slash.fill",
                iconColor: .blue,
                title: "Без рекламы",
                subtitle: "Чистый опыт чтения"
            )
            
            Divider()
                .padding(.leading, 64)
            
            SettingsRow(
                icon: "bolt.fill",
                iconColor: .green,
                title: "Высокая скорость",
                subtitle: "Масштабируемая мощность"
            )
        }
    }
    
    // MARK: - Free User Info
    
    private var freeUserInfo: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Бесплатный план")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
            
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "bolt.fill")
                        .foregroundStyle(.orange)
                    Text("Энергия для переводов (восполняется рекламой)")
                        .font(.caption)
                }
                
                HStack(spacing: 8) {
                    Image(systemName: "brain")
                        .foregroundStyle(.gray)
                    Text("Базовая модель")
                        .font(.caption)
                }
                
                HStack(spacing: 8) {
                    Image(systemName: "clock.fill")
                        .foregroundStyle(.blue)
                    Text("+5 энергии каждый час (до 30)")
                        .font(.caption)
                }
            }
            .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .padding(.top, 8)
    }
    
    // MARK: - Footer
    
    private var footerSection: some View {
        VStack(spacing: 8) {
            Text("Подписка автоматически продлевается")
                .font(.caption2)
                .foregroundStyle(.tertiary)
            
            HStack(spacing: 16) {
                Button("Условия") {
                    UIApplication.shared.open(AppConfiguration.API.termsURL)
                }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                
                Text("•")
                    .foregroundStyle(.tertiary)
                
                Button("Конфиденциальность") {
                    UIApplication.shared.open(AppConfiguration.API.privacyPolicyURL)
                }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 20)
    }
    
    // MARK: - Loading Overlay
    
    private var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.3)
                .ignoresSafeArea()
            
            VStack(spacing: 16) {
                ProgressView()
                    .scaleEffect(1.5)
                    .tint(.white)
                
                Text("Загрузка...")
                    .font(.subheadline)
                    .foregroundColor(.white)
            }
            .padding(30)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }
    
    // MARK: - Animations
    
    private func startAnimations() {
        // Reduced to only essential haptics or small reveals if needed
    }
    
    private func triggerConfetti() {
        Haptics.success()
        showConfetti = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            showConfetti = false
        }
    }
    
    // MARK: - Actions
    
    private func restorePurchases() async {
        do {
            let customerInfo = try await subscriptionManager.restorePurchases()
            if customerInfo.entitlements[RevenueCatSubscriptionManager.proEntitlementID]?.isActive == true {
                restoreMessage = "Подписка Rune Pro успешно восстановлена! 🎉"
                triggerConfetti()
            } else {
                restoreMessage = "Предыдущие покупки не найдены."
            }
            showRestoreAlert = true
        } catch {
            restoreMessage = "Не удалось восстановить: \(error.localizedDescription)"
            showRestoreAlert = true
        }
    }
}

// MARK: - Secondary Action Button

private struct SecondaryActionButton: View {
    let icon: String
    let title: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.subheadline)
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.medium)
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.white.opacity(0.1), lineWidth: 1)
            )
        }
    }
}

// MARK: - Feature Card


// MARK: - Confetti View

private struct ConfettiView: View {
    @State private var particles: [ConfettiParticle] = []
    
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                ForEach(particles) { particle in
                    Circle()
                        .fill(particle.color)
                        .frame(width: particle.size, height: particle.size)
                        .position(particle.position)
                        .opacity(particle.opacity)
                }
            }
            .onAppear {
                createParticles(in: proxy.size)
            }
        }
        .ignoresSafeArea()
    }
    
    private func createParticles(in size: CGSize) {
        let colors: [Color] = [.yellow, .orange, .pink, .purple, .blue, .green, .mint]
        
        for i in 0..<50 {
            let particle = ConfettiParticle(
                color: colors.randomElement()!,
                size: CGFloat.random(in: 6...14),
                position: CGPoint(
                    x: CGFloat.random(in: 0...size.width),
                    y: -20
                ),
                opacity: 1.0
            )
            particles.append(particle)
            
            // Animate each particle
            let delay = Double(i) * 0.02
            withAnimation(.easeOut(duration: 2.5).delay(delay)) {
                if let index = particles.firstIndex(where: { $0.id == particle.id }) {
                    particles[index].position.y = size.height + 50
                    particles[index].position.x += CGFloat.random(in: -100...100)
                    particles[index].opacity = 0
                }
            }
        }
    }
}

private struct ConfettiParticle: Identifiable {
    let id = UUID()
    let color: Color
    let size: CGFloat
    var position: CGPoint
    var opacity: Double
}



// MARK: - Preview

#Preview {
    NavigationStack {
        SubscriptionSettingsView()
            .environmentObject(RevenueCatSubscriptionManager.shared)
    }
}
