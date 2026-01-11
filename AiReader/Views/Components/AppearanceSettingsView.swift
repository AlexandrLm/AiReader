import SwiftUI

struct AppearanceSettingsView: View {
    @Binding var themeName: String
    @Binding var fontSize: Double
    @Binding var fontDesign: ReaderFont
    @Binding var lineSpacing: Double
    @Binding var paragraphSpacing: Double
    @Binding var isPagedMode: Bool
    @Binding var targetLanguage: String
    
    @Environment(\.dismiss) private var dismiss
    
    var onClearTranslations: () -> Void
    
    private let themes = ReaderTheme.allCases
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 24) {
                        themeSection
                        modeSection
                        typographySection
                        layoutSection
                        translationSection
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 20)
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
                    .foregroundStyle(.blue)
                }
            }
        }
    }
}

// MARK: - Sections

private extension AppearanceSettingsView {
    
    var themeSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("Тема оформления", icon: "paintpalette.fill")
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(themes) { theme in
                        themeButton(theme)
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 8)
            }
        }
    }
    
    var modeSection: some View {
        SettingsCard {
            HStack(spacing: 0) {
                modeButton(title: "Страницы", icon: "book.pages.fill", isSelected: isPagedMode) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        isPagedMode = true
                    }
                    Haptics.selection()
                }
                
                modeButton(title: "Свиток", icon: "scroll.fill", isSelected: !isPagedMode) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        isPagedMode = false
                    }
                    Haptics.selection()
                }
            }
            .padding(4)
            .background(Color(uiColor: .tertiarySystemFill))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
    
    var typographySection: some View {
        SettingsCard(title: "Типографика", icon: "textformat") {
            VStack(spacing: 18) {
                fontPickerGrid
                
                Divider()
                    .padding(.horizontal, -4)
                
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
    
    var fontPickerGrid: some View {
        LazyVGrid(columns: [
            GridItem(.flexible(), spacing: 10),
            GridItem(.flexible(), spacing: 10),
            GridItem(.flexible(), spacing: 10)
        ], spacing: 10) {
            ForEach(ReaderFont.allCases) { font in
                fontButton(font)
            }
        }
    }
    
    var layoutSection: some View {
        SettingsCard(title: "Интервалы", icon: "arrow.up.and.down.text.horizontal") {
            VStack(spacing: 18) {
                SettingsStepper(
                    title: "Строки",
                    value: $lineSpacing,
                    range: 0...20,
                    step: 1,
                    icon: "text.alignleft"
                )
                
                Divider()
                    .padding(.horizontal, -4)
                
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
    
    var translationSection: some View {
        SettingsCard(title: "AI Перевод", icon: "sparkles") {
            VStack(spacing: 16) {
                // Language Picker
                VStack(alignment: .leading, spacing: 10) {
                    Text("Язык перевода")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(AppConfiguration.Language.allCases) { lang in
                                languageButton(lang)
                            }
                        }
                        .padding(.horizontal, 2)
                    }
                }
                
                Divider()
                
                // Clear Cache Button
                Button(role: .destructive) {
                    Haptics.warning()
                    onClearTranslations()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "trash")
                            .font(.subheadline.weight(.medium))
                        Text("Сбросить кэш")
                            .font(.subheadline.weight(.medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.red.opacity(0.1))
                    .foregroundStyle(.red)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
    
    func languageButton(_ lang: AppConfiguration.Language) -> some View {
        let isSelected = targetLanguage == lang.rawValue
        
        return Button {
            Haptics.light()
            withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                targetLanguage = lang.rawValue
            }
        } label: {
            VStack(spacing: 4) {
                Text(lang.flag)
                    .font(.title2)
                Text(lang.displayName)
                    .font(.caption2.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? Color.blue.opacity(0.12) : Color(uiColor: .tertiarySystemFill))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(isSelected ? Color.blue.opacity(0.5) : .clear, lineWidth: 1.5)
                    }
            }
        }
        .buttonStyle(.plain)
        .scaleEffect(isSelected ? 1.05 : 1.0)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isSelected)
    }
}

// MARK: - Components

private extension AppearanceSettingsView {
    
    func sectionHeader(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.leading, 4)
    }
    
    func themeButton(_ theme: ReaderTheme) -> some View {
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
                        .frame(width: 52, height: 52)
                        .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
                        .overlay {
                            Circle()
                                .strokeBorder(
                                    isSelected ? Color.blue : Color.gray.opacity(0.15),
                                    lineWidth: isSelected ? 2.5 : 1
                                )
                        }
                    
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(theme.textColor)
                    } else {
                        Text("Aa")
                            .font(.system(size: 14, weight: .medium, design: .serif))
                            .foregroundColor(theme.textColor.opacity(0.75))
                    }
                }
                
                Text(theme.rawValue.capitalized)
                    .font(.caption2.weight(isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? .primary : .secondary)
            }
        }
        .buttonStyle(.plain)
        .scaleEffect(isSelected ? 1.08 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.65), value: isSelected)
    }
    
    func modeButton(title: String, icon: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                Text(title)
                    .font(.subheadline.weight(.medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(isSelected ? Color(uiColor: .systemBackground) : .clear)
            .foregroundStyle(isSelected ? .primary : .secondary)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .shadow(color: isSelected ? .black.opacity(0.08) : .clear, radius: 4, y: 2)
        }
        .buttonStyle(.plain)
    }
    
    func fontButton(_ font: ReaderFont) -> some View {
        let isSelected = fontDesign == font
        
        return Button {
            Haptics.light()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                fontDesign = font
            }
        } label: {
            VStack(spacing: 8) {
                Text("Aa")
                    .font(.custom(font.fontFamily ?? (font == .system ? ".AppleSystemUIFont" : "NewYork-Regular"), size: 24))
                    .fontWeight(font == .system ? .regular : .medium)
                    .fontDesign(font.design)
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .frame(height: 32)
                
                Text(font.displayName)
                    .font(.caption2.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .tertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 8)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isSelected ? Color.blue.opacity(0.12) : Color(uiColor: .tertiarySystemFill))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(isSelected ? Color.blue.opacity(0.5) : .clear, lineWidth: 1.5)
                    }
            }
        }
        .buttonStyle(.plain)
        .scaleEffect(isSelected ? 1.03 : 1.0)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isSelected)
    }
}

// MARK: - Helper Views

struct SettingsCard<Content: View>: View {
    var title: String?
    var icon: String?
    @ViewBuilder let content: Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let title {
                HStack(spacing: 8) {
                    if let icon {
                        Image(systemName: icon)
                            .foregroundStyle(.blue)
                            .font(.subheadline.weight(.semibold))
                    }
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                }
            }
            
            content
        }
        .padding(20)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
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
            if let icon {
                Image(systemName: icon)
                    .foregroundStyle(.secondary)
                    .frame(width: 24)
            }
            
            Text(title)
                .font(.body)
                .foregroundStyle(.primary)
            
            Spacer()
            
            HStack(spacing: 12) {
                stepperButton(systemName: "minus", isDisabled: value <= range.lowerBound) {
                    updateValue(-step)
                }
                
                Text("\(Int(value))")
                    .font(.body.monospacedDigit().weight(.semibold))
                    .frame(width: 36)
                    .multilineTextAlignment(.center)
                
                stepperButton(systemName: "plus", isDisabled: value >= range.upperBound) {
                    updateValue(step)
                }
            }
            .foregroundColor(.primary)
        }
    }
    
    private func stepperButton(systemName: String, isDisabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .bold))
                .frame(width: 34, height: 34)
                .background(Color(uiColor: .tertiarySystemFill))
                .clipShape(Circle())
        }
        .buttonRepeatBehavior(.enabled)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.35 : 1)
    }
    
    private func updateValue(_ delta: Double) {
        let newValue = value + delta
        guard range.contains(newValue) else { return }
        value = newValue
        Haptics.selection()
    }
}
