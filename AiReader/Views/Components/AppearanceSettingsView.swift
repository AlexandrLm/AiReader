import SwiftUI

// MARK: - Settings Tab

enum SettingsTab: String, CaseIterable, Identifiable {
    case appearance = "Вид"
    case typography = "Текст"
    case translation = "Перевод"
    
    var id: String { rawValue }
    
    var icon: String {
        switch self {
        case .appearance: return "paintpalette.fill"
        case .typography: return "textformat"
        case .translation: return "sparkles"
        }
    }
}

// MARK: - Main View

struct AppearanceSettingsView: View {
    @Binding var themeName: String
    @Binding var fontSize: Double
    @Binding var fontDesign: ReaderFont
    @Binding var lineSpacing: Double
    @Binding var paragraphSpacing: Double
    @Binding var isPagedMode: Bool
    
    @Environment(\.dismiss) private var dismiss
    
    @ObservedObject var translationManager: TranslationManager
    
    @State private var selectedTab: SettingsTab = .appearance
    
    private let themes = ReaderTheme.allCases
    
    private var currentTheme: ReaderTheme {
        ReaderTheme(rawValue: themeName) ?? .paper
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                // Adaptive Background matching the reading theme
                currentTheme.backgroundColor.ignoresSafeArea()
                
                // Subtle glass effect overlay
                LinearGradient(
                    colors: [currentTheme.tintColor.opacity(0.05), .clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Tab selector
                    tabSelector
                        .padding(.horizontal)
                        .padding(.top, 8)
                    
                    
                    // Tab content
                    TabView(selection: $selectedTab) {
                        appearanceTab
                            .tag(SettingsTab.appearance)
                        
                        typographyTab
                            .tag(SettingsTab.typography)
                        
                        translationTab
                            .tag(SettingsTab.translation)
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                }
            }
            .presentationBackground(Color.clear)
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Haptics.light()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(currentTheme.secondaryTextColor)
                    }
                }
            }
            .background(Color.clear)
            .environment(\.colorScheme, currentTheme.colorScheme)
        }
    }
    
    // MARK: - Tab Selector
    
    private var tabSelector: some View {
        Picker("Категория", selection: $selectedTab) {
            ForEach(SettingsTab.allCases) { tab in
                Label(tab.rawValue, systemImage: tab.icon).tag(tab)
            }
        }
        .pickerStyle(.segmented)
        .padding(.vertical, 8)
    }
}


// MARK: - Appearance Tab

private extension AppearanceSettingsView {
    
    var appearanceTab: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Themes
                themeSection
                
                // Reading mode
                modeSection
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .scrollContentBackground(.hidden)
    }
    
    var themeSection: some View {
        SettingsCard(title: "Тема", icon: "paintpalette.fill", theme: currentTheme) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                ForEach(themes) { theme in
                    themeButton(theme)
                }
            }
        }
    }
    
    var modeSection: some View {
        SettingsCard(title: "Режим чтения", icon: "book.pages", theme: currentTheme) {
            VStack(spacing: 12) {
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
                .background(currentTheme.textColor.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                
                Text(isPagedMode ? "Листайте влево и вправо" : "Прокрутка вверх и вниз")
                    .font(.caption)
                    .foregroundColor(currentTheme.secondaryTextColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: - Typography Tab

private extension AppearanceSettingsView {
    
    var typographyTab: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Font selection
                fontSection
                
                // Font size
                fontSizeSection
                
                // Spacing
                spacingSection
            }
            .padding(.horizontal)
            .padding(.vertical, 16)
        }
    }
    
    var fontSection: some View {
        SettingsCard(title: "Шрифт", icon: "textformat", theme: currentTheme) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ReaderFont.allCases.filter { $0.isAvailable }) { font in
                        fontButton(font)
                    }
                }
            }
        }
    }
    
    var fontSizeSection: some View {
        SettingsCard(title: "Размер шрифта", icon: "textformat.size", theme: currentTheme) {
            VStack(spacing: 14) {
                // Stepper
                HStack {
                    Text("\(Int(fontSize)) pt")
                        .font(.title2.weight(.semibold).monospacedDigit())
                        .foregroundColor(currentTheme.textColor)
                    
                    Spacer()
                    
                    HStack(spacing: 12) {
                        stepperButton(systemName: "minus", isDisabled: fontSize <= 12) {
                            fontSize = max(12, fontSize - 1)
                            Haptics.selection()
                        }
                        
                        stepperButton(systemName: "plus", isDisabled: fontSize >= 48) {
                            fontSize = min(48, fontSize + 1)
                            Haptics.selection()
                        }
                    }
                }
                
                // Progress bar
                GeometryReader { geo in
                    let progress = (fontSize - 12) / (48 - 12)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(currentTheme.textColor.opacity(0.08))
                            .frame(height: 6)
                        
                        Capsule()
                            .fill(LinearGradient(colors: [.blue.opacity(0.7), .blue], startPoint: .leading, endPoint: .trailing))
                            .frame(width: geo.size.width * progress, height: 6)
                    }
                }
                .frame(height: 6)
                .animation(.spring(response: 0.3), value: fontSize)
                
                // Quick sizes
                HStack(spacing: 0) {
                    ForEach([14, 18, 22, 28, 36], id: \.self) { size in
                        Button {
                            withAnimation(.spring(response: 0.3)) {
                                fontSize = Double(size)
                            }
                            Haptics.selection()
                        } label: {
                            Text("\(size)")
                                .font(.caption.weight(Int(fontSize) == size ? .bold : .medium).monospacedDigit())
                                .foregroundStyle(Int(fontSize) == size ? .blue : .secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .background(currentTheme.textColor.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }
    
    var spacingSection: some View {
        SettingsCard(title: "Интервалы", icon: "arrow.up.and.down.text.horizontal", theme: currentTheme) {
            VStack(spacing: 16) {
                // Line spacing
                VStack(spacing: 10) {
                    SettingsStepper(
                        title: "Межстрочный",
                        value: $lineSpacing,
                        range: 0...20,
                        step: 1,
                        theme: currentTheme,
                        icon: "text.alignleft"
                    )
                    
                    // Visual indicator
                    HStack(spacing: CGFloat(lineSpacing) * 0.4 + 2) {
                        ForEach(0..<6, id: \.self) { _ in
                            Capsule()
                                .fill(Color.blue.opacity(0.4))
                                .frame(height: 2)
                        }
                    }
                    .animation(.spring(response: 0.3), value: lineSpacing)
                }
                
                Divider()
                
                // Paragraph spacing
                VStack(spacing: 10) {
                    SettingsStepper(
                        title: "Между абзацами",
                        value: $paragraphSpacing,
                        range: 0...50,
                        step: 2,
                        theme: currentTheme,
                        icon: "paragraphsign"
                    )
                    
                    // Visual indicator
                    VStack(spacing: CGFloat(paragraphSpacing) * 0.15 + 2) {
                        Capsule()
                            .fill(Color.blue.opacity(0.4))
                            .frame(height: 2)
                        Capsule()
                            .fill(Color.blue.opacity(0.25))
                            .frame(height: 2)
                    }
                    .animation(.spring(response: 0.3), value: paragraphSpacing)
                }
            }
        }
    }
    
    private func stepperButton(systemName: String, isDisabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .bold))
        }
        .buttonStyle(.bordered)
        .buttonRepeatBehavior(.enabled)
        .disabled(isDisabled)
    }
}

// MARK: - Translation Tab

private extension AppearanceSettingsView {
    
    var translationTab: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Language selection
                languageSection
                
                // Display mode
                translationModeSection
                
                // Cache management
                cacheSection
            }
            .padding(.horizontal)
            .padding(.vertical, 16)
        }
    }
    
    var languageSection: some View {
        SettingsCard(title: "Язык перевода", icon: "text.bubble.fill", theme: currentTheme) {
            Menu {
                Picker("Выберите язык", selection: $translationManager.targetLanguage) {
                    ForEach(AppConfiguration.Language.allCases) { lang in
                        Text("\(lang.flag) \(lang.displayName)")
                            .tag(lang.rawValue)
                    }
                }
            } label: {
                HStack {
                    Text("На какой язык переводить")
                        .font(.body)
                        .foregroundColor(currentTheme.textColor)
                    
                    Spacer()
                    
                    if let selectedLang = AppConfiguration.Language(rawValue: translationManager.targetLanguage) {
                        HStack(spacing: 8) {
                            Text(selectedLang.displayName)
                                .font(.subheadline.weight(.medium))
                            Text(selectedLang.flag)
                                .font(.subheadline)
                        }
                        .foregroundStyle(.blue)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.blue.opacity(0.1))
                        .clipShape(Capsule())
                    }
                }
            }
        }
    }

    var translationModeSection: some View {
        SettingsCard(title: "Режим отображения", icon: "globe", theme: currentTheme) {
            VStack(spacing: 14) {
                // Mode selector
                VStack(spacing: 10) {
                    ForEach(TranslationDisplayMode.allCases, id: \.self) { mode in
                        translationModeRow(mode)
                    }
                }
            }
        }
    }
    
    func translationModeRow(_ mode: TranslationDisplayMode) -> some View {
        let isSelected = translationManager.displayMode == mode
        
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                translationManager.displayMode = mode
            }
            Haptics.selection()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: mode.icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(isSelected ? .blue : .secondary)
                    .frame(width: 28)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(mode.displayName)
                        .font(.body.weight(.medium))
                        .foregroundColor(currentTheme.textColor)
                    
                    Text(descriptionFor(mode))
                        .font(.caption)
                        .foregroundColor(currentTheme.secondaryTextColor)
                }
                
                Spacer()
                
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.blue)
                }
            }
            .padding(12)
            .background(isSelected ? Color.blue.opacity(0.08) : currentTheme.textColor.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isSelected ? Color.blue.opacity(0.3) : .clear, lineWidth: 1.5)
            }
        }
        .buttonStyle(.plain)
    }
    
    func descriptionFor(_ mode: TranslationDisplayMode) -> String {
        switch mode {
        case .off: return "Только оригинальный текст"
        case .replace: return "Заменять оригинал переводом"
        case .parallel: return "Оригинал и перевод вместе"
        }
    }
    
    var cacheSection: some View {
        SettingsCard(title: "Кэш переводов", icon: "externaldrive", theme: currentTheme) {
            VStack(spacing: 12) {
                HStack {
                    Image(systemName: "info.circle")
                        .foregroundColor(currentTheme.secondaryTextColor)
                    Text("Переводы сохраняются для быстрого доступа")
                        .font(.caption)
                        .foregroundColor(currentTheme.secondaryTextColor)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                
                Button(role: .destructive) {
                    Haptics.warning()
                    translationManager.clearTranslations()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "trash")
                            .font(.subheadline.weight(.medium))
                        Text("Очистить кэш")
                            .font(.subheadline.weight(.medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.red.opacity(0.1))
                    .foregroundStyle(.red)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Helpers

private extension AppearanceSettingsView {
    
    
    func sectionHeader(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.subheadline.weight(.semibold))
            .foregroundColor(currentTheme.secondaryTextColor)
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
                        .frame(width: 42, height: 42)
                        .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
                        .overlay {
                            Circle()
                                .strokeBorder(
                                    isSelected ? Color.blue : theme.textColor.opacity(0.15),
                                    lineWidth: isSelected ? 2 : 1
                                )
                        }
                    
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(theme.textColor)
                    } else {
                        Text("Aa")
                            .font(.system(size: 11, weight: .medium, design: .serif))
                            .foregroundColor(theme.textColor.opacity(0.7))
                    }
                }
                
                Text(theme.rawValue.capitalized)
                    .font(.caption2.weight(isSelected ? .bold : .medium))
                    .foregroundColor(isSelected ? currentTheme.textColor : currentTheme.secondaryTextColor)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .scaleEffect(isSelected ? 1.08 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.65), value: isSelected)
    }
    
    func modeButton(title: String, icon: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                Text(title)
                    .font(.subheadline.weight(.medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(isSelected ? currentTheme.backgroundColor : .clear)
            .foregroundColor(isSelected ? currentTheme.textColor : currentTheme.secondaryTextColor)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .shadow(color: isSelected ? .black.opacity(0.06) : .clear, radius: 2, y: 1)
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
            HStack(spacing: 10) {
                Text("Aa")
                    .font(.custom(font.fontFamily ?? (font == .system ? ".AppleSystemUIFont" : "NewYork-Regular"), size: 16))
                    .fontWeight(font == .system ? .regular : .medium)
                    .fontDesign(font.design)
                    .foregroundStyle(isSelected ? Color.blue : Color.secondary)
                
                Text(font.displayName)
                    .font(.subheadline.weight(isSelected ? .bold : .medium))
                    .foregroundColor(isSelected ? currentTheme.textColor : currentTheme.secondaryTextColor.opacity(0.85))
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background {
                Capsule()
                    .fill(isSelected ? Color.blue.opacity(0.12) : currentTheme.textColor.opacity(0.06))
                    .overlay {
                        Capsule()
                            .strokeBorder(isSelected ? Color.blue.opacity(0.4) : .clear, lineWidth: 1.5)
                    }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Helper Views

struct SettingsCard<Content: View>: View {
    var title: String?
    var icon: String?
    let theme: ReaderTheme
    @ViewBuilder let content: Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                HStack(spacing: 8) {
                    if let icon {
                        Image(systemName: icon)
                            .foregroundStyle(.blue.opacity(0.8))
                            .font(.system(size: 12, weight: .bold))
                    }
                    Text(title)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(theme.secondaryTextColor)
                        .textCase(.uppercase)
                }
                .padding(.leading, 4)
            }
            
            content
        }
        .padding(16)
        .liquidGlass(cornerRadius: 24, highlightOpacity: 0.1)
    }
}

struct SettingsStepper: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double
    let theme: ReaderTheme
    var icon: String? = nil
    
    var body: some View {
        HStack {
            if let icon {
                Image(systemName: icon)
                    .foregroundColor(theme.secondaryTextColor)
                    .frame(width: 22)
            }
            
            Text(title)
                .font(.body)
                .foregroundColor(theme.textColor)
            
            Spacer()
            
            HStack(spacing: 10) {
                stepperButton(systemName: "minus", isDisabled: value <= range.lowerBound) {
                    updateValue(-step)
                }
                
                Text("\(Int(value))")
                    .font(.body.monospacedDigit().weight(.semibold))
                    .frame(width: 32)
                    .multilineTextAlignment(.center)
                
                stepperButton(systemName: "plus", isDisabled: value >= range.upperBound) {
                    updateValue(step)
                }
            }
        }
    }
    
    private func stepperButton(systemName: String, isDisabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .bold))
                .frame(width: 30, height: 30)
                .background(theme.textColor.opacity(0.08))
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
