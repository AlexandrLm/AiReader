import SwiftUI

/// Beautiful modal overlay for claiming daily bonus
/// Shows animated energy icon, streak counter, and confetti
struct DailyBonusView: View {
    @StateObject private var energyManager = TranslationEnergyManager.shared
    @Binding var isPresented: Bool
    
    @State private var showingContent = false
    @State private var iconScale: CGFloat = 0.5
    @State private var iconRotation: Double = -30
    @State private var showConfetti = false
    @State private var bonusClaimed = false
    @State private var claimedAmount: (base: Double, streakBonus: Double) = (0, 0)
    
    var body: some View {
        ZStack {
            // Dimmed background
            Color.black.opacity(0.5)
                .ignoresSafeArea()
                .onTapGesture {
                    if bonusClaimed {
                        dismiss()
                    }
                }
            
            // Content card
            VStack(spacing: 24) {
                // Animated gift icon
                giftIcon
                
                // Title
                Text(bonusClaimed ? "Бонус получен!" : "Ежедневный бонус! 🎉")
                    .font(.title2.bold())
                    .foregroundColor(.primary)
                
                // Streak info
                if energyManager.currentStreak > 0 || !bonusClaimed {
                    streakInfo
                }
                
                // Bonus breakdown
                if bonusClaimed {
                    bonusBreakdown
                } else {
                    bonusPreview
                }
                
                // Claim button or close button
                if bonusClaimed {
                    closeButton
                } else {
                    claimButton
                }
            }
            .padding(32)
            .background(
                RoundedRectangle(cornerRadius: 28)
                    .fill(.regularMaterial)
                    .shadow(color: .black.opacity(0.2), radius: 20, x: 0, y: 10)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28)
                    .stroke(
                        LinearGradient(
                            colors: [.yellow.opacity(0.5), .orange.opacity(0.3)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2
                    )
            )
            .padding(.horizontal, 40)
            .scaleEffect(showingContent ? 1 : 0.8)
            .opacity(showingContent ? 1 : 0)
            
            // Confetti
            if showConfetti {
                ConfettiCelebrationView()
                    .allowsHitTesting(false)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                showingContent = true
            }
            animateIcon()
        }
    }
    
    // MARK: - Subviews
    
    private var giftIcon: some View {
        ZStack {
            // Glow effect
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.yellow.opacity(0.4), Color.clear],
                        center: .center,
                        startRadius: 20,
                        endRadius: 80
                    )
                )
                .frame(width: 160, height: 160)
            
            // Gift emoji
            Text(bonusClaimed ? "⚡" : "🎁")
                .font(.system(size: 70))
                .scaleEffect(iconScale)
                .rotationEffect(.degrees(iconRotation))
        }
    }
    
    private var streakInfo: some View {
        HStack(spacing: 8) {
            ForEach(0..<5, id: \.self) { day in
                let isFilled = day < (bonusClaimed ? energyManager.currentStreak : energyManager.currentStreak + 1)
                
                VStack(spacing: 4) {
                    ZStack {
                        Circle()
                            .fill(isFilled ? Color.orange : Color.gray.opacity(0.2))
                            .frame(width: 36, height: 36)
                        
                        if isFilled {
                            Text("🔥")
                                .font(.system(size: 16))
                        } else {
                            Text("\(day + 1)")
                                .font(.caption.bold())
                                .foregroundColor(.gray)
                        }
                    }
                    
                    Text("+\(Int(TranslationEnergyManager.streakBonusPerDay * Double(day + 1)))")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundColor(isFilled ? .orange : .gray)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.gray.opacity(0.1))
        )
    }
    
    private var bonusPreview: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Базовый бонус")
                    .foregroundColor(.secondary)
                Spacer()
                Text("+\(Int(TranslationEnergyManager.dailyBonusBase)) ⚡")
                    .fontWeight(.semibold)
            }
            
            let streakDays = min(energyManager.currentStreak + 1, TranslationEnergyManager.maxStreakDays)
            let streakBonus = Double(streakDays) * TranslationEnergyManager.streakBonusPerDay
            
            HStack {
                Text("Бонус за streak (\(streakDays) дн.)")
                    .foregroundColor(.secondary)
                Spacer()
                Text("+\(Int(streakBonus)) ⚡")
                    .fontWeight(.semibold)
                    .foregroundColor(.orange)
            }
            
            Divider()
            
            HStack {
                Text("Итого")
                    .fontWeight(.bold)
                Spacer()
                Text("+\(Int(TranslationEnergyManager.dailyBonusBase + streakBonus)) ⚡")
                    .font(.title3.bold())
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.yellow, .orange],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            }
        }
        .font(.subheadline)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.yellow.opacity(0.1))
        )
    }
    
    private var bonusBreakdown: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Базовый бонус")
                    .foregroundColor(.secondary)
                Spacer()
                Text("+\(Int(claimedAmount.base)) ⚡")
                    .fontWeight(.semibold)
            }
            
            if claimedAmount.streakBonus > 0 {
                HStack {
                    Text("Бонус за streak")
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("+\(Int(claimedAmount.streakBonus)) ⚡")
                        .fontWeight(.semibold)
                        .foregroundColor(.orange)
                }
            }
            
            Divider()
            
            HStack {
                Text("Получено")
                    .fontWeight(.bold)
                Spacer()
                Text("+\(Int(claimedAmount.base + claimedAmount.streakBonus)) ⚡")
                    .font(.title3.bold())
                    .foregroundColor(.green)
            }
            
            Text("Текущая энергия: \(Int(energyManager.currentEnergy))%")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .font(.subheadline)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.green.opacity(0.1))
        )
    }
    
    private var claimButton: some View {
        Button(action: claimBonus) {
            HStack(spacing: 12) {
                Image(systemName: "gift.fill")
                    .font(.title3)
                
                Text("Забрать бонус")
                    .font(.headline)
            }
            .foregroundColor(.white)
            .padding()
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(
                        LinearGradient(
                            colors: [Color.orange, Color.yellow.opacity(0.9)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            )
            .shadow(color: .orange.opacity(0.4), radius: 8, x: 0, y: 4)
        }
    }
    
    private var closeButton: some View {
        Button(action: dismiss) {
            Text("Отлично!")
                .font(.headline)
                .foregroundColor(.white)
                .padding()
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(
                            LinearGradient(
                                colors: [Color.green, Color.green.opacity(0.8)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                )
        }
    }
    
    // MARK: - Actions
    
    private func claimBonus() {
        if let bonus = energyManager.claimDailyBonus() {
            claimedAmount = bonus
            
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) {
                bonusClaimed = true
                iconScale = 1.2
            }
            
            // Show confetti
            showConfetti = true
            
            // Play haptic
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
            
            // Reset icon scale
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                withAnimation(.spring()) {
                    iconScale = 1.0
                }
            }
            
            // Hide confetti
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                showConfetti = false
            }
        }
    }
    
    private func dismiss() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            showingContent = false
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            isPresented = false
        }
    }
    
    // MARK: - Animations
    
    private func animateIcon() {
        withAnimation(.spring(response: 0.6, dampingFraction: 0.5)) {
            iconScale = 1.0
            iconRotation = 0
        }
        
        // Continuous gentle bounce
        withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true).delay(0.6)) {
            iconScale = 1.05
        }
    }
}

// MARK: - Confetti Celebration View

struct ConfettiCelebrationView: View {
    @State private var particles: [CelebrationParticle] = []
    
    var body: some View {
        ZStack {
            ForEach(particles) { particle in
                particle.shapeView
                    .frame(width: particle.size.width, height: particle.size.height)
                    .rotationEffect(.degrees(particle.rotation))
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
        let colors: [Color] = [.red, .blue, .green, .yellow, .purple, .orange, .pink, .cyan]
        let screenBounds = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.screen.bounds }
            .first ?? CGRect(x: 0, y: 0, width: 400, height: 800)
        let screenWidth = screenBounds.width
        let centerY = screenBounds.height / 2
        
        particles = (0..<60).map { _ in
            let isCircle = Bool.random()
            return CelebrationParticle(
                color: colors.randomElement()!,
                size: CGSize(
                    width: CGFloat.random(in: 8...14),
                    height: isCircle ? CGFloat.random(in: 8...14) : CGFloat.random(in: 12...20)
                ),
                position: CGPoint(
                    x: screenWidth / 2,
                    y: centerY
                ),
                rotation: Double.random(in: 0...360),
                opacity: 1.0,
                isCircle: isCircle
            )
        }
    }
    
    private func animateParticles() {
        let screenBounds = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.screen.bounds }
            .first ?? CGRect(x: 0, y: 0, width: 400, height: 800)
        let screenWidth = screenBounds.width
        let screenHeight = screenBounds.height
        
        for i in particles.indices {
            let delay = Double.random(in: 0...0.2)
            let duration = Double.random(in: 1.0...2.0)
            
            // Random direction explosion
            let angle = Double.random(in: 0...(2 * .pi))
            let distance = CGFloat.random(in: 200...400)
            let endX = screenWidth / 2 + cos(angle) * distance
            let endY = screenHeight / 2 + sin(angle) * distance + CGFloat.random(in: 100...300)
            
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                withAnimation(.easeOut(duration: duration)) {
                    if i < particles.count {
                        particles[i].position = CGPoint(x: endX, y: endY)
                        particles[i].rotation += Double.random(in: 180...720)
                        particles[i].opacity = 0
                    }
                }
            }
        }
    }
}

struct CelebrationParticle: Identifiable {
    let id = UUID()
    let color: Color
    let size: CGSize
    var position: CGPoint
    var rotation: Double
    var opacity: Double
    let isCircle: Bool
    
    @ViewBuilder
    var shapeView: some View {
        if isCircle {
            Circle()
                .fill(color)
        } else {
            Rectangle()
                .fill(color)
        }
    }
}

// MARK: - Preview

#Preview("Daily Bonus") {
    DailyBonusView(isPresented: .constant(true))
}
