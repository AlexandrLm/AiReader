import SwiftUI

/// Full-screen overlay shown when user runs out of translation energy
/// Offers option to watch ad, claim daily bonus, or upgrade to Pro
struct RewardedAdOverlay: View {
    @StateObject private var energyManager = TranslationEnergyManager.shared
    @StateObject private var adManager = RewardedAdManager.shared
    @StateObject private var subscriptionManager = RevenueCatSubscriptionManager.shared
    
    @Binding var isPresented: Bool
    var onWatchAd: () -> Void
    
    @State private var isAnimating = false
    @State private var batteryScale: CGFloat = 0.8
    @State private var showingContent = false
    @State private var showingConfetti = false
    @State private var showingSubscription = false
    @State private var energyAddedAmount: Double = 0
    
    var body: some View {
        ZStack {
            // Dimmed background
            Color.black.opacity(0.6)
                .ignoresSafeArea()
                .onTapGesture {
                    dismissOverlay()
                }
            
            // Content card
            VStack(spacing: 20) {
                // Animated battery icon
                batteryIcon
                
                // Title
                Text("Энергия закончилась")
                    .font(.title2.bold())
                    .foregroundColor(.primary)
                
                // Stats row
                statsRow
                
                // Description
                Text("Получите энергию и продолжите чтение с переводом")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                
                // Buttons
                VStack(spacing: 12) {
                    // Daily bonus button (if available)
                    if energyManager.isDailyBonusAvailable {
                        dailyBonusButton
                    }
                    
                    // Watch ad button
                    watchAdButton
                    
                    // Passive regen info
                    if energyManager.timeUntilNextRegen > 0 {
                        passiveRegenInfo
                    }
                    
                    // Divider
                    dividerWithOr
                    
                    // Pro upgrade button
                    proUpgradeButton
                }
                .padding(.top, 8)
            }
            .padding(28)
            .background(
                RoundedRectangle(cornerRadius: 24)
                    .fill(.regularMaterial)
                    .shadow(color: .black.opacity(0.2), radius: 20, x: 0, y: 10)
            )
            .padding(.horizontal, 32)
            .scaleEffect(showingContent ? 1 : 0.8)
            .opacity(showingContent ? 1 : 0)
            
            // Confetti overlay
            if showingConfetti {
                EnergyConfettiView()
                    .allowsHitTesting(false)
            }
            
            // Floating energy indicator
            if energyAddedAmount > 0 {
                floatingEnergyIndicator
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                showingContent = true
            }
            startBatteryAnimation()
            adManager.ensureAdReady()
        }
        .sheet(isPresented: $showingSubscription) {
            RevenueCatPaywallView()
        }
    }
    
    // MARK: - Subviews
    
    private var batteryIcon: some View {
        ZStack {
            // Outer glow
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.red.opacity(0.3), Color.clear],
                        center: .center,
                        startRadius: 30,
                        endRadius: 80
                    )
                )
                .frame(width: 140, height: 140)
                .scaleEffect(isAnimating ? 1.1 : 0.9)
                .animation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true), value: isAnimating)
            
            // Battery icon
            Image(systemName: "battery.0percent")
                .font(.system(size: 50))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color.red, Color.orange],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .scaleEffect(batteryScale)
                .animation(.spring(response: 0.6, dampingFraction: 0.5), value: batteryScale)
            
            // Lightning bolt overlay
            Image(systemName: "bolt.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.yellow)
                .offset(x: 0, y: 2)
                .opacity(isAnimating ? 1 : 0.3)
                .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: isAnimating)
        }
    }
    
    private var statsRow: some View {
        HStack(spacing: 16) {
            // Total chars translated
            VStack(spacing: 2) {
                Text("\(formatNumber(energyManager.totalCharsTranslated))")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                Text("символов")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            
            Divider()
                .frame(height: 30)
            
            // Money saved
            VStack(spacing: 2) {
                Text("$\(String(format: "%.2f", energyManager.estimatedMoneySaved))")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(.green)
                Text("сэкономлено")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            
            Divider()
                .frame(height: 30)
            
            // Ads watched
            VStack(spacing: 2) {
                Text("\(energyManager.totalAdsWatched)")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                Text("реклам")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.gray.opacity(0.1))
        )
    }
    
    private var dailyBonusButton: some View {
        Button(action: claimDailyBonus) {
            HStack(spacing: 12) {
                Image(systemName: "gift.fill")
                    .font(.title3)
                    .foregroundColor(.yellow)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ежедневный бонус")
                        .font(.headline)
                    
                    HStack(spacing: 4) {
                        Text("+\(Int(TranslationEnergyManager.dailyBonusBase)) энергии")
                            .font(.caption)
                        
                        if energyManager.currentStreak > 0 {
                            Text("🔥 +\(Int(Double(energyManager.currentStreak) * TranslationEnergyManager.streakBonusPerDay)) за streak")
                                .font(.caption)
                                .foregroundColor(.orange)
                        }
                    }
                    .opacity(0.9)
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .opacity(0.6)
            }
            .foregroundColor(.white)
            .padding()
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(
                        LinearGradient(
                            colors: [Color.orange, Color.yellow.opacity(0.8)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.white.opacity(0.3), lineWidth: 1)
            )
        }
    }
    
    private var watchAdButton: some View {
        Button(action: {
            onWatchAd()
            showEnergyAnimation(amount: TranslationEnergyManager.energyPerAd)
        }) {
            HStack(spacing: 12) {
                Image(systemName: "play.circle.fill")
                    .font(.title3)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("Смотреть рекламу")
                        .font(.headline)
                    Text("+50 энергии")
                        .font(.caption)
                        .opacity(0.8)
                }
                
                Spacer()
                
                if adManager.isLoading {
                    ProgressView()
                        .tint(.white)
                } else if adManager.isAdReady {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .opacity(0.6)
                }
            }
            .foregroundColor(.white)
            .padding()
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(
                        LinearGradient(
                            colors: [Color.green, Color.green.opacity(0.7)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            )
        }
        .disabled(adManager.isLoading)
        .opacity(adManager.isLoading ? 0.7 : 1)
    }
    
    private var passiveRegenInfo: some View {
        HStack(spacing: 8) {
            Image(systemName: "clock.fill")
                .foregroundColor(.blue)
            
            Text("Бесплатно +5 через \(energyManager.formattedTimeUntilRegen)")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(Color.blue.opacity(0.1))
        )
    }
    
    private var dividerWithOr: some View {
        HStack {
            Rectangle()
                .fill(Color.gray.opacity(0.3))
                .frame(height: 1)
            
            Text("или")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.horizontal, 8)
            
            Rectangle()
                .fill(Color.gray.opacity(0.3))
                .frame(height: 1)
        }
        .padding(.vertical, 4)
    }
    
    private var proUpgradeButton: some View {
        Button(action: {
            showingSubscription = true
        }) {
            HStack(spacing: 12) {
                Image(systemName: "crown.fill")
                    .font(.title3)
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.yellow, .orange],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("Безлимитный перевод")
                        .font(.headline)
                    Text("Pro подписка • без рекламы")
                        .font(.caption)
                        .opacity(0.8)
                }
                
                Spacer()
                
                Image(systemName: "sparkles")
                    .font(.caption)
                    .foregroundColor(.purple)
            }
            .foregroundColor(.white)
            .padding()
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.5, green: 0.2, blue: 0.8),
                                Color(red: 0.3, green: 0.1, blue: 0.6)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(
                        LinearGradient(
                            colors: [.purple.opacity(0.5), .pink.opacity(0.3)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
        }
    }
    
    private var floatingEnergyIndicator: some View {
        Text("+\(Int(energyAddedAmount))")
            .font(.system(size: 32, weight: .bold, design: .rounded))
            .foregroundStyle(
                LinearGradient(
                    colors: [.green, .yellow],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .shadow(color: .green.opacity(0.5), radius: 10)
            .transition(.asymmetric(
                insertion: .scale(scale: 0.5).combined(with: .opacity).combined(with: .move(edge: .bottom)),
                removal: .opacity.combined(with: .move(edge: .top))
            ))
    }
    
    // MARK: - Actions
    
    private func claimDailyBonus() {
        if let bonus = energyManager.claimDailyBonus() {
            let totalBonus = bonus.base + bonus.streakBonus
            showEnergyAnimation(amount: totalBonus)
            showConfetti()
            
            // Dismiss after animation
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                dismissOverlay()
            }
        }
    }
    
    private func showEnergyAnimation(amount: Double) {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) {
            energyAddedAmount = amount
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            withAnimation {
                energyAddedAmount = 0
            }
        }
    }
    
    private func showConfetti() {
        withAnimation {
            showingConfetti = true
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            showingConfetti = false
        }
    }
    
    // MARK: - Animations
    
    private func startBatteryAnimation() {
        isAnimating = true
        
        // Pulse animation
        withAnimation(.spring(response: 0.4, dampingFraction: 0.4)) {
            batteryScale = 1.0
        }
    }
    
    private func dismissOverlay() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            showingContent = false
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            isPresented = false
        }
    }
    
    // MARK: - Helpers
    
    private func formatNumber(_ number: Int) -> String {
        if number >= 1_000_000 {
            return String(format: "%.1fM", Double(number) / 1_000_000)
        } else if number >= 1_000 {
            return String(format: "%.1fK", Double(number) / 1_000)
        }
        return "\(number)"
    }
}

// MARK: - Energy Confetti View

private struct EnergyConfettiView: View {
    @State private var particles: [EnergyConfettiParticle] = []
    
    var body: some View {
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
            createParticles()
            animateParticles()
        }
    }
    
    private func createParticles() {
        let colors: [Color] = [.red, .blue, .green, .yellow, .purple, .orange, .pink]
        let screenWidth = UIScreen.main.bounds.width
        
        particles = (0..<50).map { _ in
            EnergyConfettiParticle(
                color: colors.randomElement()!,
                size: CGFloat.random(in: 6...12),
                position: CGPoint(
                    x: CGFloat.random(in: 0...screenWidth),
                    y: -20
                ),
                opacity: 1.0
            )
        }
    }
    
    private func animateParticles() {
        let screenHeight = UIScreen.main.bounds.height
        let screenWidth = UIScreen.main.bounds.width
        
        for i in particles.indices {
            let delay = Double.random(in: 0...0.5)
            let duration = Double.random(in: 1.5...2.5)
            
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                withAnimation(.easeOut(duration: duration)) {
                    if i < particles.count {
                        particles[i].position = CGPoint(
                            x: CGFloat.random(in: 0...screenWidth),
                            y: screenHeight + 50
                        )
                        particles[i].opacity = 0
                    }
                }
            }
        }
    }
}

private struct EnergyConfettiParticle: Identifiable {
    let id = UUID()
    let color: Color
    let size: CGFloat
    var position: CGPoint
    var opacity: Double
}

// MARK: - Preview

#Preview("Out of Energy Overlay") {
    ZStack {
        Color.white
        
        RewardedAdOverlay(
            isPresented: .constant(true),
            onWatchAd: {}
        )
    }
}
