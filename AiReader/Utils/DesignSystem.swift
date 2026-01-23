import SwiftUI

// MARK: - Reusable UI Components

/// A styled group container with a "liquid glass" appearance
struct LiquidGlassGroup<Content: View>: View {
    let title: String
    var borderWidth: CGFloat = 0.5
    @ViewBuilder let content: Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.footnote)
                .fontWeight(.bold)
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .padding(.leading, 12)
            
            VStack(spacing: 0) {
                content
            }
            .applyLiquidGlass(cornerRadius: 22, borderWidth: borderWidth)
            .shadow(color: .black.opacity(0.05), radius: 15, x: 0, y: 10)
        }
    }
}

/// A row component for settings with a modern, clean look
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
            ZStack {
                Rectangle()
                    .fill(iconColor.gradient)
                    .frame(width: 32, height: 32)
                    .cornerRadius(8)
                
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
            }
            .shadow(color: iconColor.opacity(0.3), radius: 5, y: 3)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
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
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .contentShape(Rectangle())
    }
}

// MARK: - View Modifiers

struct LiquidGlassModifier: ViewModifier {
    var cornerRadius: CGFloat = 20
    var opacity: Double = 0.4
    var lineWidth: CGFloat = 0.5
    
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .if(lineWidth > 0) { view in
                    view.overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    stops: [
                                        .init(color: .white.opacity(opacity * 0.2), location: 0),
                                        .init(color: .white.opacity(opacity * 0.05), location: 0.2),
                                        .init(color: .clear, location: 0.5),
                                        .init(color: .black.opacity(opacity * 0.1), location: 1)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: lineWidth
                            )
                    )
                }
                .shadow(color: .black.opacity(0.15), radius: 15, x: 0, y: 10)
        } else {
            content
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .if(lineWidth > 0) { view in
                    view.overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    stops: [
                                        .init(color: .white.opacity(opacity * 0.15), location: 0),
                                        .init(color: .white.opacity(opacity * 0.02), location: 0.3),
                                        .init(color: .clear, location: 0.5),
                                        .init(color: .black.opacity(opacity * 0.05), location: 1)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: lineWidth
                            )
                    )
                }
                .shadow(color: .black.opacity(0.2), radius: 12, x: 0, y: 8)
        }
    }
}

extension View {
    /// Applies a premium Liquid Glass effect, using native iOS 18 glassEffect when available.
    func liquidGlass(cornerRadius: CGFloat = 20, highlightOpacity: Double = 0.4, borderWidth: CGFloat = 0.5) -> some View {
        modifier(LiquidGlassModifier(cornerRadius: cornerRadius, opacity: highlightOpacity, lineWidth: borderWidth))
    }
    
    fileprivate func applyLiquidGlass(cornerRadius: CGFloat, borderWidth: CGFloat = 0.5) -> some View {
        self.liquidGlass(cornerRadius: cornerRadius, highlightOpacity: 0.4, borderWidth: borderWidth)
    }
}

extension Notification.Name {
    static let showRewardedAd = Notification.Name("showRewardedAd")
}

extension View {
    /// Conditionally applies a modifier/closure to the view
    @ViewBuilder
    func `if`<Content: View>(_ condition: Bool, transform: (Self) -> Content) -> some View {
        if condition {
            transform(self)
        } else {
            self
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
