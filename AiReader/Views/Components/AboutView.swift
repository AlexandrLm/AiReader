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
                            LiquidGlassGroup(title: "Настройки") {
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
                            LiquidGlassGroup(title: "О приложении") {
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
                .buttonStyle(.plain)
            }
            .tint(.white)
            .navigationTitle("Rune")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .foregroundStyle(.secondary)
                            .font(.system(size: 18, weight: .bold))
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
    
    private var refinedBackground: some View {
        Color.black
            .ignoresSafeArea()
    }
    
    private var headerSection: some View {
        VStack(spacing: 20) {
            ZStack {
                RuneLogoView(size: 110)
                    .shadow(color: .black.opacity(0.1), radius: 20, x: 0, y: 10)
            }
            
            VStack(spacing: 4) {
                Text("Rune AI")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                
                Text("Версия 1.2.0")
                    .font(.system(.footnote, design: .rounded))
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 20)
        .padding(.bottom, 10)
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

#Preview {
    AboutView()
        .environmentObject(RevenueCatSubscriptionManager.shared)
}
