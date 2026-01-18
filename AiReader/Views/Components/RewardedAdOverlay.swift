import SwiftUI

/// Full-screen overlay shown when user runs out of translation energy
/// Offers option to watch ad or wait for passive regeneration
struct RewardedAdOverlay: View {
    @StateObject private var energyManager = TranslationEnergyManager.shared
    @StateObject private var adManager = RewardedAdManager.shared
    
    @Binding var isPresented: Bool
    var onWatchAd: () -> Void
    
    @State private var isAnimating = false
    @State private var batteryScale: CGFloat = 0.8
    @State private var showingContent = false
    
    var body: some View {
        ZStack {
            // Dimmed background
            Color.black.opacity(0.6)
                .ignoresSafeArea()
                .onTapGesture {
                    dismissOverlay()
                }
            
            // Content card
            VStack(spacing: 24) {
                // Animated battery icon
                batteryIcon
                
                // Title
                Text("Энергия закончилась")
                    .font(.title2.bold())
                    .foregroundColor(.primary)
                
                // Description
                Text("Посмотрите короткую рекламу, чтобы продолжить перевод, или подождите восстановления")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                
                // Passive regen info
                if energyManager.timeUntilNextRegen > 0 {
                    passiveRegenInfo
                }
                
                // Buttons
                VStack(spacing: 12) {
                    // Watch ad button
                    watchAdButton
                    
                    // Wait button
                    waitButton
                }
                .padding(.top, 8)
            }
            .padding(32)
            .background(
                RoundedRectangle(cornerRadius: 24)
                    .fill(.regularMaterial)
                    .shadow(color: .black.opacity(0.2), radius: 20, x: 0, y: 10)
            )
            .padding(.horizontal, 40)
            .scaleEffect(showingContent ? 1 : 0.8)
            .opacity(showingContent ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                showingContent = true
            }
            startBatteryAnimation()
            adManager.ensureAdReady()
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
                .frame(width: 160, height: 160)
                .scaleEffect(isAnimating ? 1.1 : 0.9)
                .animation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true), value: isAnimating)
            
            // Battery icon
            Image(systemName: "battery.0percent")
                .font(.system(size: 60))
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
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(.yellow)
                .offset(x: 0, y: 2)
                .opacity(isAnimating ? 1 : 0.3)
                .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: isAnimating)
        }
    }
    
    private var passiveRegenInfo: some View {
        HStack(spacing: 8) {
            Image(systemName: "clock.fill")
                .foregroundColor(.blue)
            
            Text("Бесплатно +5 через \(formatTime(energyManager.timeUntilNextRegen))")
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
    
    private var watchAdButton: some View {
        Button(action: {
            onWatchAd()
            dismissOverlay()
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
    
    private var waitButton: some View {
        Button(action: {
            dismissOverlay()
        }) {
            Text("Подождать")
                .font(.subheadline.weight(.medium))
                .foregroundColor(.secondary)
                .padding()
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color.gray.opacity(0.1))
                )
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
    
    private func formatTime(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds) / 60
        let remainingSeconds = Int(seconds) % 60
        
        if minutes >= 60 {
            let hours = minutes / 60
            let remainingMinutes = minutes % 60
            return "\(hours)ч \(remainingMinutes)м"
        } else if minutes > 0 {
            return "\(minutes)м \(remainingSeconds)с"
        } else {
            return "\(remainingSeconds)с"
        }
    }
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
