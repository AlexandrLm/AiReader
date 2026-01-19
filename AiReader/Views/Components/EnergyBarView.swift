import SwiftUI

/// Animated energy bar component showing translation energy level
/// Features gradient fill, pulsing animation at low levels, streak badge, and daily bonus
struct EnergyBarView: View {
    @StateObject private var energyManager = TranslationEnergyManager.shared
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
                            .fill(Color.gray.opacity(0.2))
                        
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
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(.ultraThinMaterial)
            )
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
        HStack(spacing: 1) {
            Text("🔥")
                .font(.system(size: 8))
            Text("\(energyManager.currentStreak)")
                .font(.system(size: 8, weight: .bold, design: .rounded))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background(
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [.orange, .red],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
        )
    }
    
    /// Bank indicator showing accumulated energy in reserve
    private var bankIndicator: some View {
        HStack(spacing: 2) {
            Text(energyManager.bankLevel.icon)
                .font(.system(size: 10))
            Text("\(Int(energyManager.energyBank))")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundColor(Color(hex: energyManager.bankLevel.primaryColor))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: energyManager.bankLevel.primaryColor).opacity(0.3),
                            Color(hex: energyManager.bankLevel.secondaryColor).opacity(0.3)
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .overlay(
                    Capsule()
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color(hex: energyManager.bankLevel.primaryColor),
                                    Color(hex: energyManager.bankLevel.secondaryColor)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            lineWidth: 1
                        )
                )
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
                Text("🎁")
                    .font(.system(size: 11))
                Text("Бонус")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(LinearGradient(
                        colors: [Color.orange, Color.yellow.opacity(0.8)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ))
            )
        }
        .buttonStyle(.plain)
    }
    
    private var watchAdButton: some View {
        Button {
            onWatchAd?()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: energyManager.currentEnergy >= TranslationEnergyManager.maxEnergy - 10 ? "building.columns.fill" : "play.circle.fill")
                    .font(.system(size: 12))
                if energyManager.currentEnergy >= TranslationEnergyManager.maxEnergy - 10 {
                    // Energy nearly full - show bank deposit text
                    Text("В банк")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                } else {
                    Text("+\(Int(TranslationEnergyManager.energyPerAd))")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                }
            }
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(LinearGradient(
                        colors: energyManager.currentEnergy >= TranslationEnergyManager.maxEnergy - 10 
                            ? [Color(hex: energyManager.bankLevel.primaryColor), Color(hex: energyManager.bankLevel.secondaryColor)]
                            : [Color.green, Color.green.opacity(0.7)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ))
            )
        }
        .buttonStyle(.plain)
    }
    
    private var tooltipView: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("⚡ Энергия перевода")
                .font(.caption.bold())
            
            if energyManager.energyBank > 0 {
                HStack(spacing: 4) {
                    Text(energyManager.bankLevel.icon)
                        .font(.caption2)
                    Text("Банк: \(Int(energyManager.energyBank))")
                        .font(.caption2)
                        .foregroundColor(Color(hex: energyManager.bankLevel.primaryColor))
                }
            }
            
            if energyManager.timeUntilNextRegen > 0 && energyManager.currentEnergy < TranslationEnergyManager.passiveRegenMax {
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
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(.ultraThinMaterial)
                .shadow(radius: 4)
        )
        .frame(maxWidth: 180)
    }
    
    @ViewBuilder
    private func chargeAnimationOverlay(width: CGFloat) -> some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0),
                        Color.white.opacity(0.6),
                        Color.white.opacity(0)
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
        let colors: [Color]
        
        switch energyManager.energyColor {
        case .critical:
            colors = [Color(hex: "#FF4444"), Color(hex: "#CC0000")]
        case .warning:
            colors = [Color(hex: "#FFB800"), Color(hex: "#CC9500")]
        case .good:
            colors = [Color(hex: "#44DD44"), Color(hex: "#22AA22")]
        case .pro:
            colors = [Color(hex: "#9D4EDD"), Color(hex: "#7B2CBF")]
        }
        
        return LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
    }
    
    private var iconGradient: LinearGradient {
        energyGradient
    }
    
    private var textColor: Color {
        switch energyManager.energyColor {
        case .critical: return Color(hex: "#FF4444")
        case .warning: return Color(hex: "#CC9500")
        case .good: return Color(hex: "#22AA22")
        case .pro: return Color(hex: "#9D4EDD")
        }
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

// MARK: - Color Extension

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }
        
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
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
