import SwiftUI

struct LicenseSettingsView: View {
    @StateObject private var licenseService = LicenseService.shared
    @State private var showingPaywall = false
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Status Card
                statusCard
                
                // Info Section
                if licenseService.isPro {
                    infoSection
                }
                
                Spacer(minLength: 20)
                
                // Actions
                actionButtons
                
                if !licenseService.isPro {
                    Text("Для доступа к AI-функциям требуется авторизация корпоративным ключом.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
            }
            .padding()
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Авторизация")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingPaywall) {
            PaywallView()
        }
        .task {
            await licenseService.checkStatus()
            licenseService.requestNotificationPermission()
        }
    }
    
    // MARK: - Components
    
    private var statusCard: some View {
        VStack(spacing: 20) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Статус лицензии")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                    
                    Text(statusTitle)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundStyle(.white)
                }
                
                Spacer()
                
                Image(systemName: statusIcon)
                    .font(.system(size: 32))
                    .foregroundStyle(.white)
                    .symbolEffect(.bounce, value: licenseService.isPro)
            }
            
            Divider()
                .overlay(.white.opacity(0.2))
            
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Действует до")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.8))
                    
                    Text(expirationText)
                        .font(.body)
                        .fontWeight(.medium)
                        .foregroundStyle(.white)
                }
                
                Spacer()
                
                if let days = licenseService.daysRemaining, days <= 3 && days > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "clock.badge.exclamationmark")
                        Text("Осталось \(days) дн.")
                    }
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.red.opacity(0.8), in: Capsule())
                }
            }
        }
        .padding(24)
        .background {
            ZStack {
                if licenseService.isPro {
                    if let days = licenseService.daysRemaining, days <= 3 {
                        // Expiring Soon Gradient
                        LinearGradient(
                            colors: [.orange, .red],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    } else {
                        // Active Gradient
                        LinearGradient(
                            colors: [Color(hex: "4facfe"), Color(hex: "00f2fe")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    }
                } else {
                    // Inactive Gradient
                    LinearGradient(
                        colors: [Color.gray, Color.gray.opacity(0.6)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(licenseService.isPro ? 0.2 : 0.1), radius: 20, x: 0, y: 10)
    }
    
    private var infoSection: some View {
        VStack(spacing: 16) {
            if let key = licenseService.licenseKey {
                HStack {
                    ZStack {
                        Circle()
                            .fill(Color.blue.opacity(0.1))
                            .frame(width: 36, height: 36)
                        Image(systemName: "key.fill")
                            .foregroundStyle(.blue)
                            .font(.system(size: 14))
                    }
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ключ доступа")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(maskedKey(key))
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(.primary)
                    }
                    
                    Spacer()
                    
                    Button {
                        UIPasteboard.general.string = key
                        let generator = UINotificationFeedbackGenerator()
                        generator.notificationOccurred(.success)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                            .padding(8)
                            .background(Color(uiColor: .secondarySystemGroupedBackground))
                            .clipShape(Circle())
                    }
                }
                .padding(16)
                .background(Color(uiColor: .secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            
            // Features / Status
            HStack(spacing: 12) {
                StatusBadge(icon: "sparkles", text: "AI-перевод доступен", isActive: licenseService.isPro)
            }
        }
    }
    
    private var actionButtons: some View {
        VStack(spacing: 12) {
            if licenseService.isPro {
                Button {
                    if let url = URL(string: "https://t.me/RuneReader_bot") {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    HStack {
                        Image(systemName: "arrow.triangle.2.circlepath")
                        Text("Продлить подписку")
                    }
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.blue)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: .blue.opacity(0.3), radius: 10, x: 0, y: 5)
                }
                
                Button(role: .destructive) {
                    licenseService.removeKey()
                } label: {
                    Text("Удалить ключ")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                        .padding()
                }
            } else {
                Button {
                    showingPaywall = true
                } label: {
                    HStack {
                        Image(systemName: "key.fill")
                        Text("Ввести ключ доступа")
                    }
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.blue)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: .blue.opacity(0.3), radius: 10, x: 0, y: 5)
                }
                
                Button {
                    if let url = URL(string: "https://t.me/RuneReader_bot") {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Text("Получить ключ")
                        .font(.headline)
                        .foregroundStyle(.blue)
                        .padding()
                }
            }
        }
    }
    
    // MARK: - Helpers
    
    private var statusTitle: String {
        if licenseService.isPro {
            if let days = licenseService.daysRemaining, days <= 3 {
                return "Истекает скоро"
            }
            return "Активна"
        }
        return "Не активна"
    }
    
    private var statusIcon: String {
        if licenseService.isPro {
            if let days = licenseService.daysRemaining, days <= 3 {
                return "exclamationmark.triangle.fill"
            }
            return "checkmark.seal.fill"
        }
        return "lock.fill"
    }
    
    private var expirationText: String {
        if licenseService.isPro {
            if let date = licenseService.expirationDate {
                return date.formatted(date: .long, time: .omitted)
            }
            return "Бессрочно"
        }
        return "Нет лицензии"
    }
    
    private func maskedKey(_ key: String) -> String {
        guard key.count > 8 else { return key }
        let prefix = key.prefix(4)
        let suffix = key.suffix(4)
        return "\(prefix)...\(suffix)"
    }
}

struct StatusBadge: View {
    let icon: String
    let text: String
    let isActive: Bool
    
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(isActive ? .blue : .gray)
            
            Text(text)
                .font(.caption2)
                .fontWeight(.medium)
                .foregroundStyle(isActive ? .primary : .secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .opacity(isActive ? 1 : 0.6)
    }
}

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
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

#Preview {
    LicenseSettingsView()
}
