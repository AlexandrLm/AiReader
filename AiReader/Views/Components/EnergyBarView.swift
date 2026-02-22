import SwiftUI

/// Animated energy bar component showing translation energy level
/// Features gradient fill, pulsing animation at low levels, streak badge, and daily bonus
struct EnergyBarView: View {
    @EnvironmentObject var energyManager: TranslationEnergyManager
    @StateObject private var subscriptionManager = RevenueCatSubscriptionManager.shared
    
    /// Callback when user taps to watch ad
    var onWatchAd: (() -> Void)?
    
    @State private var isAnimatingCharge = false
    @State private var pulseScale: CGFloat = 1.0
    @State private var showingTooltip = false
    @State private var showingDailyBonusOverlay = false
    @State private var floatingNumber: Double = 0
    @State private var showFloatingNumber = false
    
    private let barHeight: CGFloat = 8
    private let cornerRadius: CGFloat = 4
    
    var body: some View {
        if !subscriptionManager.isPro {
            HStack(spacing: 10) {
                // Bank indicator (if has bank balance)
                if energyManager.energyBank > 0 {
                    bankIndicator
                }
                
                // Energy icon with pulse + streak badge
                ZStack(alignment: .topTrailing) {
                    energyIcon
                    
                    // Streak fire badge
                    if energyManager.currentStreak > 1 {
                        streakBadge
                            .offset(x: 8, y: -8)
                    }
                }
                
                // Progress bar
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        // Background track
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .fill(Color(UIColor.tertiarySystemFill))
                        
                        // Energy fill with gradient
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .fill(energyGradient)
                            .frame(width: fillWidth(for: geometry.size.width))
                            .animation(.spring(response: 0.5, dampingFraction: 0.7), value: energyManager.energyPercentage)
                        
                        // Charge animation overlay
                        if isAnimatingCharge {
                            chargeAnimationOverlay(width: geometry.size.width)
                        }
                    }
                }
                .frame(height: barHeight)
                
                // Percentage text with floating number
                ZStack {
                    energyText
                    
                    if showFloatingNumber {
                        floatingNumberView
                    }
                }
                
                // Daily bonus button or Watch ad button
                if energyManager.isDailyBonusAvailable {
                    dailyBonusButton
                } else {
                    watchAdButton
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .liquidGlass(cornerRadius: 20)
            .onTapGesture {
                withAnimation(.spring()) {
                    showingTooltip.toggle()
                }
            }
            .overlay(alignment: .bottom) {
                if showingTooltip {
                    tooltipView
                        .offset(y: 60)
                        .zIndex(100)
                        .transition(.asymmetric(
                            insertion: .scale(scale: 0.8).combined(with: .opacity),
                            removal: .opacity
                        ))
                }
            }
            .zIndex(showingTooltip ? 100 : 0)
            .onChange(of: energyManager.currentEnergy) { oldValue, newValue in
                let diff = newValue - oldValue
                if diff > 0 {
                    showEnergyAdded(diff)
                }
            }
        }
    }
    
    // MARK: - Subviews
    
    private var energyIcon: some View {
        Image(systemName: "bolt.fill")
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(iconGradient)
            .scaleEffect(pulseScale)
            .onAppear {
                startPulseIfNeeded()
            }
            .onChange(of: energyManager.energyColor) { _, newColor in
                if newColor == .critical {
                    startPulseAnimation()
                } else {
                    stopPulseAnimation()
                }
            }
    }
    
    private var streakBadge: some View {
        HStack(spacing: 2) {
            Image(systemName: "flame.fill")
                .font(.system(size: 8))
                .foregroundColor(.primary)
            Text("\(energyManager.currentStreak)")
                .font(.system(size: 8, weight: .bold, design: .rounded))
                .foregroundColor(.primary)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(
            Capsule()
                .fill(Color(UIColor.secondarySystemFill))
        )
    }
    
    /// Bank indicator showing accumulated energy in reserve
    private var bankIndicator: some View {
        HStack(spacing: 2) {
            Image(systemName: "building.columns.fill")
                .font(.system(size: 8))
                .foregroundColor(.primary)
            Text("\(Int(energyManager.energyBank))")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundColor(.primary)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(
            Capsule()
                .fill(Color(UIColor.secondarySystemFill))
        )
    }
    
    private var energyText: some View {
        Text("\(Int(energyManager.currentEnergy))%")
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundColor(textColor)
            .frame(minWidth: 36, alignment: .trailing)
    }
    
    private var floatingNumberView: some View {
        Text("+\(Int(floatingNumber))")
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundColor(.green)
            .offset(y: showFloatingNumber ? -20 : 0)
            .opacity(showFloatingNumber ? 0 : 1)
            .animation(.easeOut(duration: 0.8), value: showFloatingNumber)
    }
    
    private var dailyBonusButton: some View {
        Button {
            claimDailyBonus()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "gift.fill")
                    .font(.caption2)
                Text("Бонус")
                    .fontWeight(.bold)
            }
            .font(.caption2)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.primary)
            .foregroundColor(Color(UIColor.systemBackground))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
    
    private var watchAdButton: some View {
        Button {
            onWatchAd?()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: energyManager.currentEnergy >= AppConfiguration.Ads.maxEnergy - 10 ? "building.columns.fill" : "play.circle.fill")
                if energyManager.currentEnergy >= AppConfiguration.Ads.maxEnergy - 10 {
                    Text("В банк")
                } else {
                    Text("+\(Int(AppConfiguration.Ads.energyPerAd))")
                }
            }
            .font(.caption2.bold())
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(UIColor.secondarySystemFill))
            .foregroundColor(.primary)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
    
    private var tooltipView: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("⚡ Энергия перевода")
                .font(.caption.bold())
            
            if energyManager.energyBank > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "building.columns.fill")
                        .font(.caption2)
                    Text("Банк: \(Int(energyManager.energyBank))")
                        .font(.caption2)
                        .foregroundColor(.primary)
                }
            }
            
            if energyManager.timeUntilNextRegen > 0 && energyManager.currentEnergy < AppConfiguration.Ads.passiveRegenMax {
                Text("+5 через \(energyManager.formattedTimeUntilRegen)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            
            if energyManager.calculateBankBonus() > 0 {
                Text("Бонус: +\(String(format: "%.1f", energyManager.calculateBankBonus()))%")
                    .font(.caption2)
                    .foregroundColor(.green)
            }
        }
        .padding(8)
        .liquidGlass(cornerRadius: 8, highlightOpacity: 0.2)
        .shadow(radius: 4)
        .frame(maxWidth: 180)
    }
    
    @ViewBuilder
    private func chargeAnimationOverlay(width: CGFloat) -> some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [
                        Color.primary.opacity(0),
                        Color.primary.opacity(0.4),
                        Color.primary.opacity(0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(width: 40)
            .offset(x: isAnimatingCharge ? width : -40)
            .animation(.easeInOut(duration: 0.8), value: isAnimatingCharge)
            .mask(RoundedRectangle(cornerRadius: cornerRadius))
    }
    
    // MARK: - Computed Properties
    
    private var energyGradient: LinearGradient {
        return LinearGradient(
            colors: [Color.primary.opacity(0.6), Color.primary],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
    
    private var iconGradient: LinearGradient {
        return LinearGradient(
            colors: [Color.primary.opacity(0.8), Color.primary],
            startPoint: .top,
            endPoint: .bottom
        )
    }
    
    private var textColor: Color {
        return .primary
    }
    
    private func fillWidth(for totalWidth: CGFloat) -> CGFloat {
        totalWidth * energyManager.energyPercentage
    }
    
    // MARK: - Actions
    
    private func claimDailyBonus() {
        if let bonus = energyManager.claimDailyBonus() {
            let total = bonus.base + bonus.streakBonus
            showEnergyAdded(total)
            animateCharge()
            Haptics.success()
        }
    }
    
    private func showEnergyAdded(_ amount: Double) {
        floatingNumber = amount
        showFloatingNumber = false
        
        withAnimation(.easeOut(duration: 0.1)) {
            showFloatingNumber = true
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            showFloatingNumber = false
        }
    }
    
    // MARK: - Animations
    
    private func startPulseIfNeeded() {
        if energyManager.energyColor == .critical {
            startPulseAnimation()
        }
    }
    
    private func startPulseAnimation() {
        withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) {
            pulseScale = 1.2
        }
    }
    
    private func stopPulseAnimation() {
        withAnimation(.easeOut(duration: 0.2)) {
            pulseScale = 1.0
        }
    }
    
    /// Trigger charge animation after watching an ad
    func animateCharge() {
        isAnimatingCharge = true
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            isAnimatingCharge = false
        }
    }
}



// MARK: - Preview

#Preview("Energy Bar") {
    VStack(spacing: 20) {
        EnergyBarView()
            .padding()
        
        EnergyBarView()
            .padding()
    }
    .background(Color.gray.opacity(0.1))
}
