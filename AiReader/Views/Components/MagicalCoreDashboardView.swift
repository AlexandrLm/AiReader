import SwiftUI

struct MagicalCoreDashboardView: View {
    @Environment(TranslationEnergyManager.self) private var energyManager
    @Environment(RevenueCatSubscriptionManager.self) private var subscriptionManager
    
    var onCoreTap: (() -> Void)? = nil
    
    @State private var pulse = false
    @State private var cardsAppear = false
    @State private var innerRotate = 0.0
    @State private var energyFill: Double = 0.0
    
    private func getDayString(_ count: Int) -> String {
        let mod10 = count % 10
        let mod100 = count % 100
        if mod100 >= 11 && mod100 <= 14 { return "дней" }
        if mod10 == 1 { return "день" }
        if mod10 >= 2 && mod10 <= 4 { return "дня" }
        return "дней"
    }
    
    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                // Background ambient glow that breathes
                Circle()
                    .fill(
                        RadialGradient(
                            stops: [
                                .init(color: subscriptionManager.isPro ? .yellow.opacity(0.18) : .purple.opacity(0.18), location: 0),
                                .init(color: .blue.opacity(0.06), location: 0.5),
                                .init(color: .clear, location: 1)
                            ],
                            center: .center,
                            startRadius: 0,
                            endRadius: 100
                        )
                    )
                    .frame(width: 240, height: 240)
                    .scaleEffect(pulse ? 1.12 : 0.95)
                    .blur(radius: 15)
                    .animation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true), value: pulse)
                
                // Ring Meter / Progress (Energy)
                if !subscriptionManager.isPro {
                    Circle()
                        .stroke(Color.white.opacity(0.04), lineWidth: 10)
                        .frame(width: 150, height: 150)
                    
                    Circle()
                        .trim(from: 0, to: energyFill)
                        .stroke(
                            AngularGradient(
                                stops: [
                                    .init(color: .purple, location: 0),
                                    .init(color: .blue, location: 0.4),
                                    .init(color: .cyan, location: 1)
                                ],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 10, lineCap: .round)
                        )
                        .frame(width: 150, height: 150)
                        .rotationEffect(.degrees(-90))
                        .shadow(color: .purple.opacity(0.4), radius: 6)
                        .animation(.spring(response: 1.2, dampingFraction: 0.8), value: energyFill)
                }
                
                // Central Core containing logo
                ZStack {
                    // Outer delicate ring
                    Circle()
                        .stroke(
                            AngularGradient(colors: [.purple.opacity(0.3), .blue.opacity(0.3), .purple.opacity(0.3)], center: .center),
                            lineWidth: 1
                        )
                        .frame(width: 120, height: 120)
                        .rotationEffect(.degrees(innerRotate))
                    
                    Circle()
                        .fill(.ultraThinMaterial)
                        .frame(width: 105, height: 105)
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.15), lineWidth: 1)
                        )
                    
                    RuneLogoView(size: 65)
                        .scaleEffect(pulse ? 1.04 : 0.98)
                        .shadow(color: (subscriptionManager.isPro ? Color.yellow : Color.purple).opacity(0.4), radius: pulse ? 15 : 5)
                        .animation(.easeInOut(duration: 2.0).repeatForever(autoreverses: true), value: pulse)
                }
                .contentShape(Circle())
                .onTapGesture {
                    onCoreTap?()
                }
                
                // Floating Card 1: Words (Top Left offset)
                FloatingStatCard(
                    title: "Переведено",
                    value: "\((energyManager.totalCharsTranslated / 6).formatted())",
                    unit: "слов",
                    icon: "text.alignleft",
                    iconColor: .indigo
                )
                .offset(x: -100, y: -40)
                .scaleEffect(cardsAppear ? 1 : 0.7)
                .opacity(cardsAppear ? 1 : 0)
                .shadow(color: Color.indigo.opacity(0.18), radius: 12, x: 0, y: 6)
                
                // Floating Card 2: Streak (Bottom Right offset)
                FloatingStatCard(
                    title: "Серия",
                    value: "\(energyManager.currentStreak)",
                    unit: getDayString(energyManager.currentStreak),
                    icon: "flame.fill",
                    iconColor: .orange
                )
                .offset(x: 100, y: 40)
                .scaleEffect(cardsAppear ? 1 : 0.7)
                .opacity(cardsAppear ? 1 : 0)
                .shadow(color: Color.orange.opacity(0.18), radius: 12, x: 0, y: 6)
                
                // Glowing Particle Elements
                ParticleView()
                    .opacity(pulse ? 0.7 : 0.3)
                    .animation(.easeInOut(duration: 2).repeatForever(autoreverses: true), value: pulse)
            }
            .frame(height: 250)
            
            // Energy Numbers Details below core
            VStack(spacing: 2) {
                if !subscriptionManager.isPro {
                    Text("\(Int(energyManager.currentEnergy)) / \(Int(AppConfiguration.Ads.maxEnergy))")
                        .font(.system(size: 24, weight: .black, design: .rounded))
                    
                    Text("ЭНЕРГИЯ")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .tracking(1)
                } else {
                    Text("RUNE PRO")
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .foregroundStyle(
                            LinearGradient(colors: [.yellow, .orange], startPoint: .leading, endPoint: .trailing)
                        )
                    
                    Text("БЕЗЛИМИТНЫЙ ДОСТУП")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .tracking(1)
                }
            }
            .padding(.top, -15)
        }
        .onAppear {
            pulse = true
            withAnimation(.linear(duration: 20).repeatForever(autoreverses: false)) {
                innerRotate = 360
            }
            withAnimation(.spring(response: 0.7, dampingFraction: 0.75).delay(0.3)) {
                cardsAppear = true
            }
            // Animate energy progress
            energyFill = min(energyManager.currentEnergy / Double(AppConfiguration.Ads.maxEnergy), 1.0)
        }
    }
}

// MARK: - Subcomponents

struct FloatingStatCard: View {
    let title: String
    let value: String
    let unit: String
    let icon: String
    let iconColor: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption2)
                    .foregroundStyle(iconColor)
                Text(title)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(size: 18, weight: .black, design: .rounded))
                    .foregroundStyle(.primary)
                Text(unit)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .liquidGlass(cornerRadius: 16, highlightOpacity: 0.3)
        .frame(width: 125, alignment: .leading)
    }
}

struct ParticleView: View {
    var body: some View {
        ZStack {
            ForEach(0..<4) { i in
                Circle()
                    .fill(Color.purple.opacity(0.3))
                    .frame(width: 4, height: 4)
                    .offset(x: CGFloat.random(in: -70...70), y: CGFloat.random(in: -70...70))
                    .blur(radius: 1)
            }
        }
    }
}
