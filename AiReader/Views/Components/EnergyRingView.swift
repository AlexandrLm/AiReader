import SwiftUI

/// Animated circular energy progress view for translation energy
struct EnergyRingView: View {
    @EnvironmentObject var energyManager: TranslationEnergyManager
    @StateObject private var subscriptionManager = RevenueCatSubscriptionManager.shared
    
    var theme: ReaderTheme
    var onWatchAd: (() -> Void)?
    
    @State private var showingTooltip = false
    @State private var pulseScale: CGFloat = 1.0
    @State private var floatingNumber: Double = 0
    @State private var showFloatingNumber = false
    
    var body: some View {
        if !subscriptionManager.isPro {
            HStack(spacing: 8) {
                ringButton
                    .popover(isPresented: $showingTooltip, attachmentAnchor: .point(.bottom), arrowEdge: .top) {
                        tooltipContent
                            .presentationCompactAdaptation(.popover)
                    }
                
                actionButton
            }
            .padding(.leading, 6)
            .padding(.trailing, 8)
            .padding(.vertical, 6)
            .liquidGlass(cornerRadius: 22, highlightOpacity: 0.3)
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
            .onChange(of: energyManager.currentEnergy) { oldValue, newValue in
                let diff = newValue - oldValue
                if diff > 0 {
                    showEnergyAdded(diff)
                }
            }
        }
    }
    
    // MARK: - Subviews
    
    // The clickable energy ring
    private var ringButton: some View {
        Button {
            Haptics.light()
            showingTooltip.toggle()
        } label: {
            ZStack {
                // Background track
                Circle()
                    .stroke(Color(UIColor.tertiarySystemFill), lineWidth: 2.5)
                
                // Energy ring fill
                Circle()
                    .trim(from: 0, to: energyManager.energyPercentage)
                    .stroke(energyGradient, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(response: 0.5, dampingFraction: 0.7), value: energyManager.energyPercentage)
                
                // Center Icon
                Image(systemName: "bolt.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(iconGradient)
                    .scaleEffect(pulseScale)
                
                // Badges overlay
                ZStack(alignment: .topTrailing) {
                    Color.clear
                    if energyManager.currentStreak > 1 {
                        streakBadge
                            .offset(x: 4, y: -4)
                    } else if energyManager.energyBank > 0 {
                        bankBadge
                            .offset(x: 4, y: -4)
                    }
                }
                
                if showFloatingNumber {
                    Text("+\(Int(floatingNumber))")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(.green)
                        .offset(y: -25)
                        .opacity(showFloatingNumber ? 0 : 1)
                        .animation(.easeOut(duration: 0.8), value: showFloatingNumber)
                }
            }
            .frame(width: 32, height: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Энергия перевода: \(Int(energyManager.currentEnergy))%")
    }
    
    // Quick action button (Bonus / Watch Ad) inside the pill
    @ViewBuilder
    private var actionButton: some View {
        if energyManager.isDailyBonusAvailable {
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
                .padding(.vertical, 8)
                .background(Color.primary)
                .foregroundColor(Color(UIColor.systemBackground))
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        } else {
            Button {
                onWatchAd?()
            } label: {
                HStack(spacing: 2) {
                    Image(systemName: energyManager.currentEnergy >= AppConfiguration.Ads.maxEnergy - 10 ? "building.columns.fill" : "play.circle.fill")
                    if energyManager.currentEnergy >= AppConfiguration.Ads.maxEnergy - 10 {
                        Text("В банк")
                    } else {
                        Text("+\(Int(AppConfiguration.Ads.energyPerAd))")
                    }
                }
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color(UIColor.tertiarySystemFill))
                .foregroundColor(.primary)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }
    
    // Complex tooltip popover logic
    private var tooltipContent: some View {
        VStack(spacing: 12) {
            Text("Энергия перевода")
                .font(.headline)
            
            HStack(spacing: 20) {
                VStack {
                    Text("\(Int(energyManager.currentEnergy))%")
                        .font(.title2.bold())
                        .foregroundColor(Color.primary)
                    Text("Текущая")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                if energyManager.energyBank > 0 {
                    VStack {
                        Text("\(Int(energyManager.energyBank))")
                            .font(.title2.bold())
                            .foregroundColor(.blue)
                        Text("В банке")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            
            if energyManager.timeUntilNextRegen > 0 && energyManager.currentEnergy < AppConfiguration.Ads.passiveRegenMax {
                Text("+5 энергии через \(energyManager.formattedTimeUntilRegen)")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .padding()
        .frame(width: 200)
        .background(theme.backgroundColor)
    }
    
    private var streakBadge: some View {
        HStack(spacing: 1) {
            Image(systemName: "flame.fill")
                .font(.system(size: 8))
            Text("\(energyManager.currentStreak)")
                .font(.system(size: 8, weight: .bold, design: .rounded))
        }
        .foregroundColor(.white)
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background(Color.orange)
        .clipShape(Capsule())
        .shadow(color: .orange.opacity(0.3), radius: 2)
    }
    
    private var bankBadge: some View {
        HStack(spacing: 1) {
            Image(systemName: "building.columns.fill")
                .font(.system(size: 7))
        }
        .foregroundColor(.white)
        .padding(4)
        .background(Color.blue)
        .clipShape(Circle())
        .shadow(color: .blue.opacity(0.3), radius: 2)
    }
    
    // MARK: - Computed Properties
    
    private var energyGradient: LinearGradient {
        let colors: [Color]
        switch energyManager.energyColor {
        case .good: colors = [.green, .mint]
        case .warning: colors = [.yellow, .orange]
        case .critical: colors = [.red, .red.opacity(0.8)]
        case .pro: colors = [.purple, .blue]
        }
        return LinearGradient(
            colors: colors,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
    
    private var iconGradient: LinearGradient {
        LinearGradient(
            colors: [Color.primary.opacity(0.7), Color.primary],
            startPoint: .top,
            endPoint: .bottom
        )
    }
    
    // MARK: - Actions
    
    private func claimDailyBonus() {
        if let bonus = energyManager.claimDailyBonus() {
            let total = bonus.base + bonus.streakBonus
            showEnergyAdded(total)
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
        withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
            pulseScale = 1.3
        }
    }
    
    private func stopPulseAnimation() {
        withAnimation(.easeOut(duration: 0.3)) {
            pulseScale = 1.0
        }
    }
}

// MARK: - Preview
#Preview("Energy Ring View") {
    EnergyRingView(theme: .paper)
        .environmentObject(TranslationEnergyManager.shared)
        .padding()
        .background(Color.black)
}
