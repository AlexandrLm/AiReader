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
    
    // Animation states
    @State private var animateHeader = false
    @State private var animateFeatures = false
    @State private var shimmerOffset: CGFloat = -200
    @State private var pulseScale: CGFloat = 1.0
    @State private var showConfetti = false
    
    var body: some View {
        ZStack {
            // Animated background
            backgroundView
            
            ScrollView {
                VStack(spacing: 28) {
                    // Hero Header
                    heroHeader
                    
                    // Status Card
                    statusCard
                        .offset(y: animateHeader ? 0 : 30)
                        .opacity(animateHeader ? 1 : 0)
                    
                    // Action Buttons
                    actionButtons
                        .offset(y: animateHeader ? 0 : 40)
                        .opacity(animateHeader ? 1 : 0)
                    
                    // Features Grid
                    featuresSection
                    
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
        .navigationTitle("Подписка")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: startAnimations)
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
    }
    
    // MARK: - Background
    
    private var backgroundView: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()
            
            GeometryReader { proxy in
                let size = proxy.size
                
                // Animated gradient orbs
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                subscriptionManager.isPro ? .yellow.opacity(0.3) : .blue.opacity(0.2),
                                .clear
                            ],
                            center: .center,
                            startRadius: 0,
                            endRadius: size.width * 0.6
                        )
                    )
                    .frame(width: size.width * 1.2)
                    .position(x: size.width * 0.8, y: -size.height * 0.1)
                    .blur(radius: 60)
                    .animation(.easeInOut(duration: 4).repeatForever(autoreverses: true), value: animateHeader)
                
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [.purple.opacity(0.15), .clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: size.width * 0.5
                        )
                    )
                    .frame(width: size.width)
                    .position(x: size.width * 0.2, y: size.height * 0.5)
                    .blur(radius: 50)
            }
            .ignoresSafeArea()
        }
    }
    
    // MARK: - Hero Header
    
    private var heroHeader: some View {
        VStack(spacing: 16) {
            // Animated Crown
            ZStack {
                // Glow effect for Pro users
                if subscriptionManager.isPro {
                    Circle()
                        .fill(.yellow.opacity(0.3))
                        .frame(width: 140, height: 140)
                        .blur(radius: 30)
                        .scaleEffect(pulseScale)
                }
                
                // Crown with 3D effect
                ZStack {
                    // Shadow base
                    Image(systemName: "crown.fill")
                        .font(.system(size: 70))
                        .foregroundStyle(.black.opacity(0.2))
                        .offset(y: 5)
                        .blur(radius: 5)
                    
                    // Main crown
                    Image(systemName: "crown.fill")
                        .font(.system(size: 70))
                        .foregroundStyle(
                            subscriptionManager.isPro
                                ? LinearGradient(
                                    colors: [.yellow, .orange, .yellow.opacity(0.8)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                : LinearGradient(
                                    colors: [.gray.opacity(0.4), .gray.opacity(0.2)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                        )
                        .shadow(color: subscriptionManager.isPro ? .yellow.opacity(0.5) : .clear, radius: 10)
                }
                .scaleEffect(animateHeader ? 1 : 0.7)
                .rotationEffect(.degrees(animateHeader ? 0 : -10))
            }
            
            // Title
            Text(subscriptionManager.isPro ? "Rune Pro" : "Станьте Pro")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundStyle(
                    subscriptionManager.isPro
                        ? LinearGradient(colors: [.yellow, .orange], startPoint: .leading, endPoint: .trailing)
                        : LinearGradient(colors: [.primary, .primary], startPoint: .leading, endPoint: .trailing)
                )
            
            // Subtitle
            Text(subscriptionManager.isPro
                 ? "Спасибо за поддержку! 💛"
                 : "Разблокируйте весь потенциал Rune")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 20)
        .scaleEffect(animateHeader ? 1 : 0.9)
        .opacity(animateHeader ? 1 : 0)
    }
    
    // MARK: - Status Card
    
    private var statusCard: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        // Status indicator
                        Circle()
                            .fill(subscriptionManager.isPro ? .green : .orange)
                            .frame(width: 10, height: 10)
                            .overlay(
                                Circle()
                                    .stroke(subscriptionManager.isPro ? .green.opacity(0.3) : .orange.opacity(0.3), lineWidth: 3)
                                    .scaleEffect(pulseScale)
                            )
                        
                        Text(subscriptionManager.isPro ? "Активна" : "Бесплатный план")
                            .font(.headline)
                            .fontWeight(.semibold)
                    }
                    
                    // Subscription details
                    if subscriptionManager.isPro {
                        if let renewalMessage = subscriptionManager.smartRenewalMessage {
                            HStack(spacing: 4) {
                                Image(systemName: "calendar")
                                    .font(.caption)
                                Text(renewalMessage)
                                    .font(.caption)
                            }
                            .foregroundStyle(subscriptionManager.isSubscriptionExpiringSoon ? .orange : .secondary)
                        }
                        
                        if let typeName = subscriptionManager.subscriptionTypeDisplayName {
                            Text("Тариф: \(typeName)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Text("Ограниченный функционал")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                
                Spacer()
                
                // Pro badge or upgrade hint
                if subscriptionManager.isPro {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.green, .mint],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                } else {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title)
                        .foregroundStyle(.blue)
                }
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.05), radius: 15, y: 5)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: subscriptionManager.isPro
                            ? [.yellow.opacity(0.3), .orange.opacity(0.1)]
                            : [.white.opacity(0.3), .white.opacity(0.1)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
    }
    
    // MARK: - Action Buttons
    
    private var actionButtons: some View {
        VStack(spacing: 12) {
            if !subscriptionManager.isPro {
                // Upgrade button with shimmer
                Button {
                    Haptics.medium()
                    showPaywall = true
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [.blue, .purple],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                        
                        // Shimmer effect
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        .clear,
                                        .white.opacity(0.3),
                                        .clear
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .offset(x: shimmerOffset)
                            .mask(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                            )
                        
                        HStack(spacing: 10) {
                            Image(systemName: "sparkles")
                                .font(.title3)
                            Text("Перейти на Pro")
                                .font(.headline)
                                .fontWeight(.bold)
                        }
                        .foregroundColor(.white)
                    }
                    .frame(height: 56)
                    .shadow(color: .blue.opacity(0.4), radius: 15, y: 8)
                }
                .scaleEffect(pulseScale * 0.98 + 0.02)
            }
            
            // Secondary buttons
            HStack(spacing: 12) {
                // Restore button
                SecondaryActionButton(
                    icon: "arrow.clockwise",
                    title: "Восстановить"
                ) {
                    Haptics.light()
                    Task { await restorePurchases() }
                }
                
                if subscriptionManager.isPro {
                    // Manage subscription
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
    }
    
    // MARK: - Features Section
    
    private var featuresSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Возможности Pro")
                .font(.title3)
                .fontWeight(.bold)
                .padding(.leading, 4)
            
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                FeatureCard(
                    icon: "infinity",
                    title: "Без лимитов",
                    description: "Неограниченные переводы без рекламы",
                    gradient: [.orange, .yellow],
                    delay: 0.0,
                    animate: animateFeatures
                )
                
                FeatureCard(
                    icon: "brain.head.profile",
                    title: "AI+",
                    description: "Премиальная AI модель для лучшего качества",
                    gradient: [.purple, .pink],
                    delay: 0.1,
                    animate: animateFeatures
                )
                
                FeatureCard(
                    icon: "play.slash.fill",
                    title: "Без рекламы",
                    description: "Чтение без прерываний",
                    gradient: [.blue, .cyan],
                    delay: 0.2,
                    animate: animateFeatures
                )
                
                FeatureCard(
                    icon: "bolt.fill",
                    title: "Приоритет",
                    description: "Быстрая обработка запросов",
                    gradient: [.green, .mint],
                    delay: 0.3,
                    animate: animateFeatures
                )
            }
            
            // Free tier info
            if !subscriptionManager.isPro {
                freeUserInfo
            }
        }
        .padding(.top, 8)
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
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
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
        // Header animation
        withAnimation(.spring(response: 0.7, dampingFraction: 0.7)) {
            animateHeader = true
        }
        
        // Features stagger animation
        withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.3)) {
            animateFeatures = true
        }
        
        // Pulse animation
        withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
            pulseScale = 1.05
        }
        
        // Shimmer animation
        withAnimation(.linear(duration: 2).repeatForever(autoreverses: false)) {
            shimmerOffset = 400
        }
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
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.primary.opacity(0.05), lineWidth: 1)
            )
        }
    }
}

// MARK: - Feature Card

private struct FeatureCard: View {
    let icon: String
    let title: String
    let description: String
    let gradient: [Color]
    let delay: Double
    let animate: Bool
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Icon with gradient background
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: gradient,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 44, height: 44)
                
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundColor(.white)
            }
            .shadow(color: gradient[0].opacity(0.3), radius: 8, y: 4)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .frame(height: 160)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.2), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.03), radius: 10, y: 5)
        .opacity(animate ? 1 : 0)
        .offset(y: animate ? 0 : 30)
        .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(delay), value: animate)
    }
}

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
