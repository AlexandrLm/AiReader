import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var subscriptionManager: RevenueCatSubscriptionManager
    
    // Animation states
    @State private var animateHeader = false
    @State private var appearContent = false
    
    var body: some View {
        NavigationStack {
            ZStack {
                // Background
                refinedBackground
                
                ScrollView {
                    VStack(spacing: 32) {
                        // Header
                        headerSection
                            .scaleEffect(animateHeader ? 1 : 0.9)
                            .opacity(animateHeader ? 1 : 0)
                        
                        // Content
                        VStack(spacing: 24) {
                            // Settings Group
                            GlassGroup(title: "Настройки") {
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
                            
                            // About Group
                            GlassGroup(title: "О приложении") {
                                NavigationLink(destination: AboutDetailsView()) {
                                    SettingsRow(
                                        icon: "sparkles",
                                        iconColor: .purple,
                                        title: "Что такое Rune?",
                                        subtitle: "История магии перевода"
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
                                
                                Divider()
                                    .padding(.leading, 56)
                                
                                NavigationLink(destination: UserAgreementView()) {
                                    SettingsRow(
                                        icon: "doc.text.fill",
                                        iconColor: .secondary,
                                        title: "Пользовательское соглашение",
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
            }
            .navigationTitle("Rune")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(.secondary)
                            .font(.title2)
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
        }
    }
    
    private var refinedBackground: some View {
        ZStack {
            // Base fill
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()
            
            // Subtle gradients for depth
            GeometryReader { proxy in
                let size = proxy.size
                
                Circle()
                    .fill(Color.blue.opacity(0.1))
                    .frame(width: size.width * 1.2)
                    .position(x: size.width * 0.8, y: -size.height * 0.2)
                    .blur(radius: 80)
                
                Circle()
                    .fill(Color.purple.opacity(0.1))
                    .frame(width: size.width)
                    .position(x: 0, y: size.height * 0.4)
                    .blur(radius: 60)
            }
            .ignoresSafeArea()
        }
    }
    
    private var headerSection: some View {
        VStack(spacing: 16) {
            ZStack {
                RuneLogoView(size: 100)
                    .shadow(color: .blue.opacity(0.3), radius: 15, x: 0, y: 10)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
    }

    private var subscriptionSubtitle: String {
        if !subscriptionManager.isPro {
            return "Бесплатный план"
        }
        
        if let expirationDate = subscriptionManager.subscriptionExpirationDate {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .none
            formatter.locale = Locale(identifier: "ru_RU")
            return "Активна до " + formatter.string(from: expirationDate)
        }
        
        return "Rune Pro активирован"
    }
}

// MARK: - Story View Components
struct AboutDetailsView: View {
    @State private var scrollOffset: CGFloat = 0
    
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    
                    // Hero Section
                    StoryHelper.HeroSection(
                        title: "Магия Rune",
                        subtitle: "Больше, чем просто читалка.",
                        gradient: LinearGradient(colors: [.blue.opacity(0.6), .purple.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .frame(height: 300)
                    
                    VStack(spacing: 40) {
                        // Section 1: The Magic
                        StoryHelper.FeatureCard(
                            icon: "wand.and.stars",
                            color: .indigo,
                            title: "Контекстный AI-перевод",
                            description: "Rune не просто переводит слова. Он читает мысли автора.\n\nАнализируя сюжет и стиль, наш AI понимает игру слов и подтекст, превращая чтение на иностранном языке в удовольствие."
                        )
                        
                        // Section 2: Smart Library
                        StoryHelper.FeatureCard(
                            icon: "books.vertical.fill",
                            color: .orange,
                            title: "Ваша библиотека",
                            description: "FB2, EPUB, TXT — Rune всеяден.\n\nКрасивые обложки, умная сортировка и мгновенный поиск. Ваша коллекция книг никогда не выглядела так хорошо."
                        )
                        
                        // Section 3: Reading Experience
                        StoryHelper.FeatureCard(
                            icon: "textformat.size",
                            color: .teal,
                            title: "Комфорт для глаз",
                            description: "От 'Сепии' до глубокого OLED-черного. Настройте шрифты и отступы под себя. Читайте часами, не уставая."
                        )

                        // Section 4: Privacy
                        StoryHelper.FeatureCard(
                            icon: "lock.shield.fill",
                            color: .green,
                            title: "Полная приватность",
                            description: "Ваши книги — только ваши. Мы не храним тексты на серверах. Вся магия происходит анонимно и безопасно."
                        )
                        
                        // Closing
                        VStack(spacing: 16) {
                            RuneLogoView(size: 60)
                            Text("Rune Team")
                                .font(.headline)
                            Text("Сделано с вниманием к деталям.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.top, 40)
                        .padding(.bottom, 60)
                    }
                    .padding(24)
                    .background(Color(uiColor: .systemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                    .offset(y: -40) // Overlap effect
                }
            }
            .background(Color(uiColor: .systemBackground))
            .ignoresSafeArea()
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

enum StoryHelper {
    struct HeroSection: View {
        let title: String
        let subtitle: String
        let gradient: LinearGradient
        
        var body: some View {
            ZStack {
                gradient
                    .ignoresSafeArea()
                
                VStack(spacing: 12) {
                    Spacer()
                    Text(title)
                        .font(.system(size: 40, weight: .bold, design: .serif))
                        .foregroundStyle(.white)
                        .shadow(radius: 10)
                    
                    Text(subtitle)
                        .font(.title3)
                        .fontWeight(.medium)
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    Spacer()
                }
                .padding(.bottom, 40)
            }
        }
    }
    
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

// MARK: - Helper Components (Reused)

struct GlassGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.footnote)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .padding(.leading, 8)
            
            VStack(spacing: 0) {
                content
            }
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground).opacity(0.8))
            )
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(.white.opacity(0.2), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.03), radius: 10, x: 0, y: 4)
        }
    }
}

struct SettingsRow<Accessory: View>: View {
    let icon: String
    let iconColor: Color
    let title: String
    let subtitle: String?
    @ViewBuilder let accessory: Accessory
    
    init(
        icon: String,
        iconColor: Color = .blue,
        title: String,
        subtitle: String? = nil,
        @ViewBuilder accessory: () -> Accessory = { EmptyView() }
    ) {
        self.icon = icon
        self.iconColor = iconColor
        self.title = title
        self.subtitle = subtitle
        self.accessory = accessory()
    }
    
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(iconColor.gradient)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(.primary)
                
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            
            Spacer()
            
            accessory
            
            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .contentShape(Rectangle()) // Makes the whole row tappable
    }
}

// MARK: - User Guide View
struct UserGuideView: View {
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    
                    // Hero Section
                    StoryHelper.HeroSection(
                        title: "Гайд по Rune",
                        subtitle: "Как работает энергия и переводы",
                        gradient: LinearGradient(colors: [.orange.opacity(0.6), .red.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .frame(height: 300)
                    
                    VStack(spacing: 40) {
                        
                        // Intro
                        VStack(spacing: 16) {
                            Text("Добро пожаловать!")
                                .font(.title2.bold())
                            
                            Text("AiReader — умная читалка, которая помогает читать книги на иностранных языках с помощью продвинутого ИИ-перевода.")
                                .multilineTextAlignment(.center)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.bottom, 20)
                        
                        // Section 1: Energy
                        StoryHelper.FeatureCard(
                            icon: "bolt.fill",
                            color: .yellow,
                            title: "Как работает Энергия",
                            description: "В основе бесплатной версии лежит механика Энергии — «топлива» для ИИ.\n\n• 1 единица ≈ 300 символов (один абзац)\n• Лимит: 100 единиц\n• Восстанавливается сама (+5 в час)"
                        )
                        
                        // Section 2: Bonus
                        StoryHelper.FeatureCard(
                            icon: "gift.fill",
                            color: .pink,
                            title: "Как получить больше?",
                            description: "Закончилась энергия? Есть способы пополнить запас:\n\n• Ежедневный бонус: +20 просто за вход (+бонус за серию дней)\n• Просмотр рекламы: +50 энергии мгновенно"
                        )
                        
                        // Section 3: Pro
                        StoryHelper.FeatureCard(
                            icon: "crown.fill",
                            color: .purple,
                            title: "AiReader Pro",
                            description: "Для тех, кто читает много.\n\n• Бесконечная энергия\n• Отключение рекламы\n• Доступ к лучшим моделям перевода"
                        )
                        
                        // Closing
                        VStack(spacing: 16) {
                            RuneLogoView(size: 60)
                            Text("Приятного чтения!")
                                .font(.headline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.top, 40)
                        .padding(.bottom, 60)
                    }
                    .padding(24)
                    .background(Color(uiColor: .systemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                    .offset(y: -40) // Overlap effect
                }
            }
            .background(Color(uiColor: .systemBackground))
            .ignoresSafeArea()
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

#Preview {
    AboutView()
        .environmentObject(RevenueCatSubscriptionManager.shared)
}
