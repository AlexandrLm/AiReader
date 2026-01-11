import SwiftUI

struct AppearanceSettingsView: View {
    @Binding var themeName: String
    @Binding var fontSize: Double
    @Binding var fontDesign: ReaderFont
    @Binding var lineSpacing: Double
    @Binding var paragraphSpacing: Double
    @Binding var parallelMode: Bool
    @Binding var isPagedMode: Bool
    
    @Environment(\.dismiss) private var dismiss
    
    var onClearTranslations: () -> Void
    
    let themes = ReaderTheme.allCases
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 24) {
                        // Theme Section (Horizontal Scroll)
                        themeSection
                        
                        // Mode Section (Paged/Scroll)
                        modeSection
                        
                        // Typography Section (Font, Size)
                        typographySection
                        
                        // Layout Section (Spacing)
                        layoutSection
                        
                        // Translation Section
                        translationSection
                    }
                    .padding(.horizontal)
                    .padding(.top, 20)
                    .padding(.bottom, 40)
                }
            }
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") {
                        Haptics.light()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
    
    // MARK: - Sections
    
    private var themeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Тема", systemImage: "paintpalette")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
            
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(themes) { theme in
                        themeButton(theme)
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 8)
            }
            // Add a subtle background/container for the scroll view if desired,
            // but horizontal scrolling bubbles often look better clean.
        }
    }
    
    private var modeSection: some View {
        SettingsCard {
            Picker("Режим чтения", selection: $isPagedMode) {
                Label("Страницы", systemImage: "rectangle.split.3x1")
                    .tag(true)
                Label("Свиток", systemImage: "scroll")
                    .tag(false)
            }
            .pickerStyle(.segmented)
            .onChange(of: isPagedMode) { _, _ in
                Haptics.selection()
            }
        }
    }
    
    private var typographySection: some View {
        SettingsCard(title: "Шрифт", icon: "textformat") {
            VStack(spacing: 20) {
                // Font Family
                Picker("Шрифт", selection: $fontDesign) {
                    ForEach(ReaderFont.allCases) { font in
                        Text(font.rawValue).tag(font)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: fontDesign) { _, _ in
                    Haptics.selection()
                }
                
                Divider()
                
                // Font Size
                SettingsStepper(
                    title: "Размер",
                    value: $fontSize,
                    range: 12...48,
                    step: 1,
                    icon: "textformat.size"
                )
            }
        }
    }
    
    private var layoutSection: some View {
        SettingsCard(title: "Отступы", icon: "arrow.up.and.down.text.horizontal") {
            VStack(spacing: 20) {
                SettingsStepper(
                    title: "Строки",
                    value: $lineSpacing,
                    range: 0...20,
                    step: 1,
                    icon: "list.dash"
                )
                
                Divider()
                
                SettingsStepper(
                    title: "Абзацы",
                    value: $paragraphSpacing,
                    range: 0...50,
                    step: 2,
                    icon: "paragraphsign"
                )
            }
        }
    }
    
    private var translationSection: some View {
        SettingsCard(title: "AI Перевод", icon: "sparkles") {
            VStack(spacing: 16) {
                Toggle(isOn: $parallelMode) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Параллельный режим")
                                .font(.body)
                                .foregroundColor(.primary)
                            Text("Показывать оригинал и перевод")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    } icon: {
                        Image(systemName: "doc.on.doc")
                            .foregroundStyle(.blue)
                    }
                }
                .onChange(of: parallelMode) { _, _ in
                    Haptics.light()
                }
                
                Divider()
                
                Button(role: .destructive) {
                    Haptics.warning()
                    onClearTranslations()
                } label: {
                    Label("Сбросить кэш переводов", systemImage: "trash")
                        .font(.subheadline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.bordered)
                .tint(.red)
            }
        }
    }
    
    // MARK: - Components
    
    private func themeButton(_ theme: ReaderTheme) -> some View {
        let isSelected = themeName == theme.rawValue
        
        return Button {
            Haptics.light()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                themeName = theme.rawValue
            }
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(theme.backgroundColor)
                        .frame(width: 50, height: 50)
                        .shadow(color: Color.black.opacity(0.1), radius: 4, x: 0, y: 2)
                        .overlay(
                            Circle()
                                .stroke(isSelected ? Color.blue : Color.gray.opacity(0.2), lineWidth: isSelected ? 3 : 1)
                        )
                    
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(theme.textColor)
                    }
                    
                    // "Aa" preview inside the bubble
                    if !isSelected {
                        Text("Aa")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(theme.textColor.opacity(0.7))
                    }
                }
                
                Text(theme.rawValue.capitalized)
                    .font(.caption2)
                    .foregroundColor(isSelected ? .blue : .secondary)
                    .fontWeight(isSelected ? .bold : .regular)
            }
        }
        .scaleEffect(isSelected ? 1.05 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isSelected)
    }
}

// MARK: - Helper Views

struct SettingsCard<Content: View>: View {
    var title: String?
    var icon: String?
    @ViewBuilder let content: Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let title = title {
                HStack(spacing: 8) {
                    if let icon = icon {
                        Image(systemName: icon)
                            .foregroundStyle(.blue)
                            .font(.headline)
                    }
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                }
                .padding(.bottom, 4)
            }
            
            content
        }
        .padding(20)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.03), radius: 5, x: 0, y: 2)
    }
}

struct SettingsStepper: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double
    var icon: String? = nil
    

    
    var body: some View {
        HStack {
            if let icon = icon {
                Image(systemName: icon)
                    .foregroundStyle(.secondary)
                    .frame(width: 24)
            }
            
            Text(title)
                .font(.body)
                .foregroundStyle(.primary)
            
            Spacer()
            
            HStack(spacing: 12) {
                // Decrease Button
                Button {
                    updateValue(-step)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 16, weight: .medium))
                        .frame(width: 36, height: 36)
                        .background(Color(uiColor: .tertiarySystemFill))
                        .clipShape(Circle())
                }
                .buttonRepeatBehavior(.enabled)
                .disabled(value <= range.lowerBound)
                
                // Value Display
                Text("\(Int(value))")
                    .font(.body.monospacedDigit())
                    .fontWeight(.semibold)
                    .frame(width: 36)
                    .multilineTextAlignment(.center)
                
                // Increase Button
                Button {
                    updateValue(step)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .medium))
                        .frame(width: 36, height: 36)
                        .background(Color(uiColor: .tertiarySystemFill))
                        .clipShape(Circle())
                }
                .buttonRepeatBehavior(.enabled)
                .disabled(value >= range.upperBound)
            }
            .foregroundColor(.primary)
        }
    }
    
    private func updateValue(_ delta: Double) {
        let newValue = value + delta
        if range.contains(newValue) {
            value = newValue
            Haptics.selection()
        }
    }
}
