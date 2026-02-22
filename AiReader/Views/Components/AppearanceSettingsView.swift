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
                
                // Dimensions (Font size & Spacing)
                dimensionsSection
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
    
    var dimensionsSection: some View {
        SettingsCard(title: "Размер и Интервалы", icon: "slider.vertical.3", theme: currentTheme) {
            HStack(spacing: 20) {
                VerticalSlider(
                    title: "Шрифт",
                    value: $fontSize,
                    range: 12...48,
                    step: 1,
                    theme: currentTheme,
                    icon: "textformat.size"
                )
                
                VerticalSlider(
                    title: "Строка",
                    value: $lineSpacing,
                    range: 0...20,
                    step: 1,
                    theme: currentTheme,
                    icon: "line.3.horizontal"
                )
                
                VerticalSlider(
                    title: "Абзац",
                    value: $paragraphSpacing,
                    range: 0...50,
                    step: 2,
                    theme: currentTheme,
                    icon: "paragraphsign"
                )
            }
            .frame(height: 180)
        }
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

struct VerticalSlider: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double
    let theme: ReaderTheme
    var icon: String
    
    var body: some View {
        VStack(spacing: 12) {
            GeometryReader { geo in
                let progress = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
                
                ZStack(alignment: .bottom) {
                    // Background track
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(theme.textColor.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(theme.textColor.opacity(0.05), lineWidth: 1)
                        )
                    
                    // Filled track
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(theme.textColor.opacity(0.18))
                        .frame(height: max(0, geo.size.height * progress))
                    
                    // Overlay text and icon
                    VStack {
                        Text("\(Int(value))")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundColor(theme.textColor.opacity(0.9))
                            .padding(.top, 16)
                            
                        Spacer()
                        
                        Image(systemName: icon)
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(theme.textColor.opacity(0.7))
                            .padding(.bottom, 16)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            let percent = 1.0 - (gesture.location.y / geo.size.height)
                            let clampedPercent = max(0, min(1, percent))
                            let exactValue = range.lowerBound + (range.upperBound - range.lowerBound) * clampedPercent
                            
                            let steppedValue = round(exactValue / step) * step
                            
                            if value != steppedValue {
                                value = steppedValue
                                Haptics.selection()
                            }
                        }
                )
            }
            
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundColor(theme.secondaryTextColor)
                .lineLimit(1)
        }
    }
}
