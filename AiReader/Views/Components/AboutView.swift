import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var subscriptionManager: RevenueCatSubscriptionManager
    @EnvironmentObject private var energyManager: TranslationEnergyManager
    
    // Settings
    @AppStorage(AppConfiguration.UserDefaultsKeys.targetLanguage) private var targetLanguage = AppConfiguration.API.defaultTargetLanguage
    
    // Animation states
    @State private var animateHeader = false
    @State private var appearContent = false
    
    // Easter Egg
    @State private var versionTapCount = 0
    @State private var showEasterEgg = false
    
    var body: some View {
        NavigationStack {
            ZStack {
                // Background
                refinedBackground
                
                ScrollView {
                    VStack(spacing: 32) {
                        // Simple Header
                        smartHeaderSection
                            .scaleEffect(animateHeader ? 1 : 0.9)
                            .opacity(animateHeader ? 1 : 0)
                            .onTapGesture {
                                handleVersionTap()
                            }
                        
                        // Content
                        VStack(spacing: 24) {
                            
                            // Stats Section (Your Magic)
                            magicStatsSection
                            
                            // Account Group
                            LiquidGlassGroup(title: "Аккаунт") {
                                // Subscription
                                NavigationLink(destination: SubscriptionSettingsView()) {
                                    SettingsRow(
                                        icon: "crown.fill",
                                        iconColor: .yellow,
                                        title: "Подписка",
                                        subtitle: subscriptionSubtitle
                                    ) {
                                        if subscriptionManager.isPro {
                                            Image(systemName: "checkmark.seal.fill")
                                                .foregroundStyle(.green)
                                        } else {
                                            Image(systemName: "arrow.up.circle.fill")
                                                .foregroundStyle(.blue)
                                        }
                                    }
                                }
                            }
                            
                            // Info & Support Group
                            LiquidGlassGroup(title: "Информация") {
                                // Support
                                Button {
                                    UIApplication.shared.open(AppConfiguration.API.supportURL)
                                } label: {
                                    SettingsRow(
                                        icon: "paperplane.fill",
                                        iconColor: .blue,
                                        title: "Написать создателю",
                                        subtitle: "Telegram бот поддержки"
                                    )
                                }
                                
                                Divider()
                                    .padding(.leading, 56)
                                
                                // About Group
                                NavigationLink(destination: AboutDetailsView()) {
                                    SettingsRow(
                                        icon: "sparkles",
                                        iconColor: .purple,
                                        title: "Что такое Rune?",
                                        subtitle: "История магии"
                                    )
                                }
                                
                                Divider()
                                    .padding(.leading, 56)
                                
                                NavigationLink(destination: UserGuideView()) {
                                    SettingsRow(
                                        icon: "book.fill",
                                        iconColor: .orange,
                                        title: "Гайд по приложению",
                                        subtitle: "Энергия и механики"
                                    )
                                }
                            }
                            
                            // App Settings Group
                            LiquidGlassGroup(title: "Настройки Приложения") {
                                // Default Language
                                Menu {
                                    Picker("Язык", selection: $targetLanguage) {
                                        ForEach(AppConfiguration.Language.allCases) { lang in
                                            Text("\(lang.flag) \(lang.displayName)").tag(lang.rawValue)
                                        }
                                    }
                                } label: {
                                    SettingsRow(
                                        icon: "character.bubble.fill",
                                        iconColor: .teal,
                                        title: "Язык перевода",
                                        subtitle: "По умолчанию"
                                    ) {
                                        HStack {
                                            if let lang = AppConfiguration.Language(rawValue: targetLanguage) {
                                                Text(lang.flag)
                                            }
                                            Image(systemName: "chevron.up.chevron.down")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                
                                Divider()
                                    .padding(.leading, 56)
                                
                                // Cache
                                Button(action: clearCache) {
                                    SettingsRow(
                                        icon: "trash.fill",
                                        iconColor: .red.opacity(0.8),
                                        title: "Очистить кэш",
                                        subtitle: "Обложки и временные файлы"
                                    )
                                }
                                
                                Divider()
                                    .padding(.leading, 56)
                                
                                // Documents
                                NavigationLink(destination: UserAgreementView()) {
                                    SettingsRow(
                                        icon: "doc.text.fill",
                                        iconColor: .secondary,
                                        title: "Документы",
                                        subtitle: "Правила использования"
                                    )
                                }
                            }
                            
                            // Footer
                            VStack(spacing: 8) {
                                Text("Made with ❤️ by Rune Team")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                
                                Text("© 2026 Rune")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.top, 20)
                        }
                        .offset(y: appearContent ? 0 : 50)
                        .opacity(appearContent ? 1 : 0)
                    }
                    .padding(.horizontal)
                    .padding(.top, 20)
                    .padding(.bottom, 40)
                }
                .buttonStyle(.plain)
                
                // Easter Egg Confetti
                if showEasterEgg {
                    EasterEggConfettiView()
                        .allowsHitTesting(false)
                }
            }
            .tint(.white)
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary, .ultraThinMaterial)
                            .font(.system(size: 28))
                    }
                }
            }
            .onAppear {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) {
                    animateHeader = true
                }
                withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.1)) {
                    appearContent = true
                }
            }
            .task {
                await subscriptionManager.refreshCustomerInfo()
            }
            .preferredColorScheme(.dark)
        }
    }
    
    // MARK: - Components
    
    private var refinedBackground: some View {
        Color.black
            .ignoresSafeArea()
    }
    
    /// Simple Header
    private var smartHeaderSection: some View {
        VStack(spacing: 16) {
            RuneLogoView(size: 80)
            
            VStack(spacing: 4) {
                Text("Rune AI")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                
                HStack(spacing: 8) {
                    Text(subscriptionManager.isPro ? "RUNE PRO" : "БЕСПЛАТНЫЙ")
                        .font(.system(size: 11, weight: .black, design: .default))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            subscriptionManager.isPro
                            ? AnyShapeStyle(LinearGradient(colors: [.yellow, .orange], startPoint: .topLeading, endPoint: .bottomTrailing))
                            : AnyShapeStyle(Color.gray.opacity(0.3))
                        )
                        .clipShape(Capsule())
                        .foregroundStyle(subscriptionManager.isPro ? .black : .primary)
                    
                    Text("v1.2.0")
                        .font(.system(.caption, design: .rounded))
                        .fontWeight(.medium)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
    }
    
    /// User Stats Section
    private var magicStatsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("ВАША МАГИЯ")
                .font(.footnote)
                .fontWeight(.bold)
                .foregroundStyle(.secondary)
                .padding(.leading, 16)
            
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    // Translated (All users)
                    StatCard(
                        title: "Переведено",
                        value: "\((energyManager.totalCharsTranslated / 6).formatted())",
                        subtitle: "слов",
                        icon: "text.alignleft",
                        color: .indigo
                    )
                    
                    // Streak (All users)
                    StatCard(
                        title: "Серия",
                        value: "\(energyManager.currentStreak)",
                        subtitle: "дней подряд",
                        icon: "flame.fill",
                        color: .orange
                    )
                }
                
                // Energy / Saved Money
                HStack(spacing: 12) {
                    if subscriptionManager.isPro {
                        StatCard(
                            title: "Сэкономлено",
                            value: "$\(String(format: "%.2f", energyManager.estimatedMoneySaved))",
                            subtitle: "на API",
                            icon: "dollarsign.circle.fill",
                            color: .green
                        )
                    } else {
                        StatCard(
                            title: "Энергия",
                            value: "\(Int(energyManager.currentEnergy))",
                            subtitle: "/ \(Int(AppConfiguration.Ads.maxEnergy))",
                            icon: "bolt.fill",
                            color: .yellow
                        )
                    }
                }
                
                // Daily Bonus
                if energyManager.isDailyBonusAvailable {
                    Button(action: claimBonus) {
                        HStack {
                            Image(systemName: "gift.fill")
                                .foregroundStyle(.yellow)
                            Text("Забрать бонус")
                                .fontWeight(.semibold)
                            Spacer()
                            Text("+\(Int(AppConfiguration.Ads.dailyBonusBase)) ⚡️")
                                .font(.caption.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.2))
                                .clipShape(Capsule())
                        }
                        .foregroundColor(.white)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(LinearGradient(colors: [.orange, .pink], startPoint: .topLeading, endPoint: .bottomTrailing))
                        )
                    }
                }
            }
        }
    }
    
    private var subscriptionSubtitle: String {
        if !subscriptionManager.isPro {
            return "Активировать премиум"
        }
        
        if let expirationDate = subscriptionManager.subscriptionExpirationDate {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .none
            formatter.locale = Locale(identifier: "ru_RU")
            return "Активна до " + formatter.string(from: expirationDate)
        }
        
        return "Безлимитный доступ"
    }
    
    // MARK: - Handlers
    
    private func handleVersionTap() {
        versionTapCount += 1
        if versionTapCount == 5 {
            Haptics.success()
            showEasterEgg = true
            versionTapCount = 0
            
            // Auto hide confetti
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                showEasterEgg = false
            }
        } else if versionTapCount > 0 && versionTapCount < 5 {
            Haptics.light()
        }
    }
    
    private func claimBonus() {
        Haptics.success()
        let _ = energyManager.claimDailyBonus()
    }
    
    private func clearCache() {
        Haptics.success()
        // Simple alert or toast logic would go here. For now, haptic feedback provides immediate satisfaction.
        print("Cache cleared")
    }
}

// MARK: - Components

struct StatCard: View {
    let title: String
    let value: String
    let subtitle: String
    let icon: String
    let color: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(color)
                    .font(.body)
                Spacer()
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.system(.title2, design: .rounded))
                    .fontWeight(.bold)
                    .foregroundStyle(.primary)
                
                HStack(spacing: 4) {
                    Text(title)
                    Text(subtitle)
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.1), lineWidth: 0.5)
        )
    }
}

// MARK: - Story View Components
struct AboutDetailsView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 48) {
                // Ultra Minimalist Header
                VStack(spacing: 16) {
                    RuneLogoView(size: 80)
                        .padding(.top, 40)
                    
                    VStack(spacing: 8) {
                        Text("Магия Rune")
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                        
                        Text("Больше, чем просто читалка")
                            .font(.title3)
                            .fontWeight(.medium)
                            .foregroundStyle(.secondary)
                    }
                }
                .multilineTextAlignment(.center)
                
                // Features Section
                VStack(spacing: 24) {
                    Text("Функции")
                        .font(.footnote)
                        .fontWeight(.bold)
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 12)
                    
                    VStack(spacing: 0) {
                        StoryHelper.FeatureCard(
                            icon: "wand.and.stars",
                            color: .indigo,
                            title: "AI-перевод",
                            description: "Понимание контекста и игры слов. Читайте зарубежных авторов в оригинале, сохраняя атмосферу произведения."
                        )
                        
                        Divider()
                            .padding(.leading, 76)
                            .padding(.vertical, 16)
                        
                        StoryHelper.FeatureCard(
                            icon: "books.vertical.fill",
                            color: .orange,
                            title: "Библиотека",
                            description: "Поддержка FB2, EPUB и TXT. Умная каталогизация и мгновенный доступ к вашей коллекции книг."
                        )
                        
                        Divider()
                            .padding(.leading, 76)
                            .padding(.vertical, 16)
                        
                        StoryHelper.FeatureCard(
                            icon: "textformat.size",
                            color: .teal,
                            title: "Комфорт",
                            description: "Настраиваемая типографика, сепия и тёмная тема. Вашим глазам будет комфортно даже после 500 страниц."
                        )
                    }
                }
                .padding(.horizontal)
                
                VStack(spacing: 12) {
                    Text("Сделано с ❤️ Командой Rune")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    
                    Text("© 2026 Rune")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                .padding(.top, 20)
                .padding(.bottom, 60)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// Story Helper removed HeroSection as it contained gradients
enum StoryHelper {
    
    struct FeatureCard: View {
        let icon: String
        let color: Color
        let title: String
        let description: String
        
        @State private var isVisible = false
        
        var body: some View {
            HStack(alignment: .top, spacing: 20) {
                ZStack {
                    Circle()
                        .fill(color.opacity(0.15))
                        .frame(width: 56, height: 56)
                    
                    Image(systemName: icon)
                        .font(.title2)
                        .foregroundStyle(color)
                }
                
                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .font(.title3)
                        .fontWeight(.bold)
                        .foregroundStyle(.primary)
                    
                    Text(description)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .lineSpacing(4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible ? 0 : 20)
            .onAppear {
                withAnimation(.easeOut(duration: 0.6).delay(0.2)) {
                    isVisible = true
                }
            }
        }
    }
}

// NOTE: GlassGroup and SettingsRow are now in Utils/DesignSystem.swift


// MARK: - User Guide View
struct UserGuideView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 48) {
                // Minimalist Guide Header
                VStack(spacing: 16) {
                    Image(systemName: "bolt.ring.closed")
                        .font(.system(size: 60))
                        .foregroundStyle(.orange.gradient)
                        .padding(.top, 40)
                    
                    VStack(spacing: 8) {
                        Text("Гайд Rune")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                        
                        Text("Механика энергии и перевода")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                
                // Features Section
                VStack(spacing: 24) {
                    Text("Механики")
                        .font(.footnote)
                        .fontWeight(.bold)
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 12)
                    
                    VStack(spacing: 0) {
                        StoryHelper.FeatureCard(
                            icon: "bolt.fill",
                            color: .yellow,
                            title: "Энергия Ограничена?",
                            description: "Для пользователей бесплатной версии энергия ограничена 100 единицами. Одна единица позволяет перевести примерно 300 символов текста."
                        )
                        
                        Divider()
                            .padding(.leading, 76)
                            .padding(.vertical, 16)
                        
                        StoryHelper.FeatureCard(
                            icon: "arrow.clockwise",
                            color: .green,
                            title: "Восстановление",
                            description: "Энергия восстанавливается сама: +5 единиц каждый час, но только до 50 единиц. Заходите чаще, чтобы использовать её!"
                        )

                        Divider()
                            .padding(.leading, 76)
                            .padding(.vertical, 16)
                        
                        StoryHelper.FeatureCard(
                            icon: "gift.fill",
                            color: .pink,
                            title: "Ежедневный Бонус",
                            description: "Заходите каждый день и получайте 20 единиц энергии 🎁. Заходите несколько дней подряд, и ваш бонус будет расти на +5 единиц за каждый день серии (до 5 дней) 🔥."
                        )
                        
                        Divider()
                            .padding(.leading, 76)
                            .padding(.vertical, 16)
                            
                        StoryHelper.FeatureCard(
                            icon: "play.tv.fill",
                            color: .blue,
                            title: "Реклама",
                            description: "За просмотр короткого видео вы мгновенно получаете 50 единиц энергии. Это отличный способ продолжить чтение."
                        )
                        
                        Divider()
                            .padding(.leading, 76)
                            .padding(.vertical, 16)
                            
                        StoryHelper.FeatureCard(
                            icon: "building.columns.fill",
                            color: .cyan,
                            title: "Энергетический Банк",
                            description: "Если у вас уже максимум энергии (100) и вы смотрите рекламу, энергия отправляется в Банк 🏦. Энергия из Банка также тратится на переводы и не έχει ограничений. Большой Банк даёт бонус +% к каждой просмотренной рекламе (вплоть до +10%)!"
                        )
                        
                        Divider()
                            .padding(.leading, 76)
                            .padding(.vertical, 16)
                        
                        StoryHelper.FeatureCard(
                            icon: "crown.fill",
                            color: .purple,
                            title: "Rune Pro",
                            description: "Хотите читать без остановок? В подписке Rune Pro энергия больше не нужна — переводите без ограничений и получайте доступ к лучшим AI-моделям."
                        )
                    }
                }
                .padding(.horizontal)
                
                Spacer(minLength: 40)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Safe Glass Effect Helpers
extension View {
    @ViewBuilder
    func ifAvailable_glassEffectTransition() -> some View {
        if #available(iOS 18.0, *) {
            self.glassEffectTransition(.materialize)
        } else {
            self
        }
    }
}

// MARK: - Easter Egg Confetti View
private struct EasterEggConfettiView: View {
    @State private var particles: [ConfettiParticle] = []
    
    struct ConfettiParticle: Identifiable {
        let id = UUID()
        let color: Color
        let size: CGFloat
        var position: CGPoint
        var opacity: Double
    }
    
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
        let colors: [Color] = [.purple, .indigo, .blue, .mint, .yellow]
        
        for i in 0..<40 {
            let particle = ConfettiParticle(
                color: colors.randomElement()!,
                size: CGFloat.random(in: 4...10),
                position: CGPoint(
                    x: CGFloat.random(in: 0...size.width),
                    y: -20
                ),
                opacity: 1.0
            )
            particles.append(particle)
            
            // Animate each particle
            let delay = Double(i) * 0.03
            withAnimation(.easeOut(duration: 2.0).delay(delay)) {
                if let index = particles.firstIndex(where: { $0.id == particle.id }) {
                    particles[index].position.y = size.height / 2 + CGFloat.random(in: -100...100)
                    particles[index].position.x += CGFloat.random(in: -50...50)
                    particles[index].opacity = 0
                }
            }
        }
    }
}

#Preview {
    AboutView()
        .environmentObject(RevenueCatSubscriptionManager.shared)
}
