import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var licenseService = LicenseService.shared
    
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
                                NavigationLink(destination: LicenseSettingsView()) {
                                    SettingsRow(
                                        icon: "key.fill",
                                        iconColor: .orange,
                                        title: "Лицензия и Доступ",
                                        subtitle: licenseService.isPro ? "PRO активирован" : "Базовая версия"
                                    ) {
                                        if licenseService.isPro {
                                            Image(systemName: "checkmark.seal.fill")
                                                .foregroundStyle(.green)
                                        } else {
                                            Image(systemName: "exclamationmark.triangle.fill")
                                                .foregroundStyle(.orange)
                                        }
                                    }
                                }
                            }
                            
                            // About Group
                            GlassGroup(title: "О приложении") {
                                NavigationLink(destination: AboutDetailsView()) {
                                    SettingsRow(
                                        icon: "info.circle.fill",
                                        iconColor: .blue,
                                        title: "Что нового",
                                        subtitle: "Версия 1.0.0"
                                    )
                                }
                                
                                Divider()
                                    .padding(.leading, 56)
                                
                                NavigationLink(destination: TermsView()) {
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
                                Text("Made with ❤️ by AiReader Team")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                
                                Text("© 2026 AiReader")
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
            .navigationTitle("AiReader")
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
                // Replacing system image with an abstract "App Icon" representation
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [.blue, .purple],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 80, height: 80)
                    .shadow(color: .blue.opacity(0.3), radius: 15, x: 0, y: 10)
                
                Image(systemName: "book.pages.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(.white)
            }
            
            VStack(spacing: 6) {
                Text("AiReader")
                    .font(.title.weight(.bold))
                    .fontDesign(.rounded)
                
                Text("Умное чтение без границ")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }
}

// MARK: - Helper Components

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

// MARK: - Placeholder Detail Views

struct AboutDetailsView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("AiReader использует передовые технологии искусственного интеллекта для перевода и анализа текстов прямо во время чтения. Мы стремимся сделать чтение на иностранных языках доступным и комфортным для каждого.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                
                Text("Функции:")
                    .font(.headline)
                
                VStack(alignment: .leading, spacing: 12) {
                    FeatureRow(icon: "sparkles", text: "AI-перевод контекста")
                    FeatureRow(icon: "book", text: "Поддержка FB2 и EPUB")
                    FeatureRow(icon: "paintpalette", text: "Гибкая настройка внешнего вида")
                }
            }
            .padding()
        }
        .navigationTitle("О приложении")
        .background(Color(uiColor: .systemGroupedBackground))
    }
}

struct TermsView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Пользовательское соглашение")
                    .font(.title2.bold())
                
                Text("Используя приложение AiReader, вы соглашаетесь с тем, что переводы выполняются с использованием сторонних сервисов искусственного интеллекта. Разработчик не несет ответственности за точность автоматического перевода.")
                    .foregroundStyle(.secondary)
                
                Text("Конфиденциальность")
                    .font(.headline)
                    .padding(.top, 8)
                
                Text("Мы не храним текст ваших книг на наших серверах. Отправляются только фрагменты текста, необходимые для перевода.")
                    .foregroundStyle(.secondary)
            }
            .padding()
        }
        .navigationTitle("Соглашение")
        .background(Color(uiColor: .systemGroupedBackground))
    }
}

struct FeatureRow: View {
    let icon: String
    let text: String
    
    var body: some View {
        HStack {
            Image(systemName: icon)
                .foregroundStyle(.blue)
                .frame(width: 24)
            Text(text)
        }
    }
}

#Preview {
    AboutView()
}
