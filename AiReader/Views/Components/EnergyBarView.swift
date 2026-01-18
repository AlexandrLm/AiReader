import SwiftUI

/// Animated energy bar component showing translation energy level
/// Features gradient fill, pulsing animation at low levels, and charge animation
struct EnergyBarView: View {
    @StateObject private var energyManager = TranslationEnergyManager.shared
    @StateObject private var subscriptionManager = RevenueCatSubscriptionManager.shared
    
    /// Callback when user taps to watch ad
    var onWatchAd: (() -> Void)?
    
    @State private var isAnimatingCharge = false
    @State private var pulseScale: CGFloat = 1.0
    @State private var showingTooltip = false
    
    private let barHeight: CGFloat = 8
    private let cornerRadius: CGFloat = 4
    
    var body: some View {
        if !subscriptionManager.isPro {
            HStack(spacing: 12) {
                // Energy icon with pulse
                energyIcon
                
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
                
                // Percentage text
                energyText
                
                // Watch ad button
                if !energyManager.isOutOfEnergy {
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
                        .offset(y: 50)
                        .transition(.asymmetric(
                            insertion: .scale(scale: 0.8).combined(with: .opacity),
                            removal: .opacity
                        ))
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
    
    private var energyText: some View {
        Text("\(Int(energyManager.currentEnergy))%")
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundColor(textColor)
            .frame(minWidth: 36, alignment: .trailing)
    }
    
    private var watchAdButton: some View {
        Button {
            onWatchAd?()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 12))
                Text("+50")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(LinearGradient(
                        colors: [Color.green, Color.green.opacity(0.7)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ))
            )
        }
        .buttonStyle(.plain)
    }
    
    private var tooltipView: some View {
        VStack(spacing: 4) {
            Text("⚡ Энергия перевода")
                .font(.caption.bold())
            
            if energyManager.timeUntilNextRegen > 0 {
                Text("+5 через \(formatTime(energyManager.timeUntilNextRegen))")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            
            Text("Посмотрите рекламу для +50 энергии")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(.ultraThinMaterial)
                .shadow(radius: 4)
        )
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
    
    // MARK: - Helpers
    
    private func formatTime(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds) / 60
        let remainingSeconds = Int(seconds) % 60
        
        if minutes >= 60 {
            let hours = minutes / 60
            let remainingMinutes = minutes % 60
            return "\(hours)ч \(remainingMinutes)м"
        } else if minutes > 0 {
            return "\(minutes)м"
        } else {
            return "\(remainingSeconds)с"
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

#Preview("Energy Bar - Good") {
    VStack {
        EnergyBarView()
            .padding()
    }
    .background(Color.gray.opacity(0.1))
}

#Preview("Energy Bar - Low") {
    VStack {
        EnergyBarView()
            .padding()
            .onAppear {
                // Simulate low energy for preview
            }
    }
    .background(Color.gray.opacity(0.1))
}
