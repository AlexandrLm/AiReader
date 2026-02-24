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
                // Tab selector (Close by swiping down, drag indicator is visible)
                tabSelector
                    .padding(.horizontal)
                    .padding(.top, 20)
                    .padding(.bottom, 8)
                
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
        .background(Color.clear)
        .environment(\.colorScheme, currentTheme.colorScheme)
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
        SettingsCard(title: "Размер и Интервалы", icon: "slider.horizontal.3", theme: currentTheme) {
            VStack(spacing: 12) {
                PremiumStepper(
                    title: "Размер шрифта",
                    value: $fontSize,
                    range: 12...48,
                    step: 1,
                    theme: currentTheme,
                    icon: "textformat.size"
                )
                
                Rectangle()
                    .fill(currentTheme.textColor.opacity(0.06))
                    .frame(height: 1)
                    .padding(.leading, 36)
                
                PremiumStepper(
                    title: "Строки",
                    value: $lineSpacing,
                    range: 0...20,
                    step: 1,
                    theme: currentTheme,
                    icon: "line.3.horizontal"
                )
                
                Rectangle()
                    .fill(currentTheme.textColor.opacity(0.06))
                    .frame(height: 1)
                    .padding(.leading, 36)
                
                PremiumStepper(
                    title: "Абзацы",
                    value: $paragraphSpacing,
                    range: 0...50,
                    step: 2,
                    theme: currentTheme,
                    icon: "paragraphsign"
                )
            }
        }
    }
}

// MARK: - Translation Tab

private extension AppearanceSettingsView {
    
    var translationTab: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Translation Settings (Language + Mode)
                SettingsCard(title: "Настройки перевода", icon: "globe", theme: currentTheme) {
                    VStack(spacing: 12) {
                        // Language SelectorRow
                        languageSelectorRow
                        
                        Divider()
                            .background(currentTheme.textColor.opacity(0.1))
                        
                        // Mode selectors in a compact horizontal stack or segmented picker shape
                        compactModeSelector
                    }
                }
                
                // Cache management - compact single row
                compactCacheSection
            }
            .padding(.horizontal)
            .padding(.vertical, 16)
        }
    }
    
    var languageSelectorRow: some View {
        HStack {
            Image(systemName: "text.bubble.fill")
                .foregroundColor(currentTheme.secondaryTextColor)
                .frame(width: 20)
            
            Text("Язык перевода:")
                .font(.subheadline)
                .foregroundColor(currentTheme.textColor)
            
            Spacer()
            
            Menu {
                Picker("Выберите язык", selection: $translationManager.targetLanguage) {
                    ForEach(AppConfiguration.Language.allCases) { lang in
                        Text("\(lang.flag) \(lang.displayName)")
                            .tag(lang.rawValue)
                    }
                }
            } label: {
                if let selectedLang = AppConfiguration.Language(rawValue: translationManager.targetLanguage) {
                    HStack(spacing: 4) {
                        Text(selectedLang.displayName)
                            .font(.subheadline.weight(.medium))
                        Text(selectedLang.flag)
                            .font(.body)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2)
                            .opacity(0.5)
                            .padding(.leading, 2)
                    }
                    .foregroundStyle(.blue)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.blue.opacity(0.1))
                    .clipShape(Capsule())
                }
            }
        }
    }

    var compactModeSelector: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Отображение")
                .font(.footnote.weight(.medium))
                .foregroundColor(currentTheme.secondaryTextColor)
            
            HStack(spacing: 8) {
                ForEach(TranslationDisplayMode.allCases, id: \.self) { mode in
                    compactTranslationModeRow(mode)
                }
            }
        }
    }
    
    func compactTranslationModeRow(_ mode: TranslationDisplayMode) -> some View {
        let isSelected = translationManager.displayMode == mode
        
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                translationManager.displayMode = mode
            }
            Haptics.selection()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: mode.icon)
                    .font(.system(size: 16, weight: isSelected ? .semibold : .medium))
                
                Text(mode.displayName)
                    .font(.caption2.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 4)
            .background(isSelected ? Color.blue.opacity(0.12) : currentTheme.textColor.opacity(0.04))
            .foregroundStyle(isSelected ? Color.blue : currentTheme.secondaryTextColor)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isSelected ? Color.blue.opacity(0.3) : .clear, lineWidth: 1.5)
            }
        }
        .buttonStyle(.plain)
    }
    
    // Obsolete but kept to satisfy protocol/compiler if it existed
    func translationModeRow(_ mode: TranslationDisplayMode) -> some View {
        EmptyView() // Kept around if needed, but we use compact translation mode instead
    }
    func descriptionFor(_ mode: TranslationDisplayMode) -> String { "" }
    
    var compactCacheSection: some View {
        Button {
            Haptics.warning()
            translationManager.clearTranslations()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "trash")
                    .foregroundColor(.red.opacity(0.8))
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("Очистить кэш переводов")
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(.red)
                    Text("Удалить сохраненные переводы")
                        .font(.caption2)
                        .foregroundColor(currentTheme.secondaryTextColor)
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.red.opacity(0.5))
            }
            .padding(14)
            .background(Color.red.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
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
                            .foregroundStyle(theme.secondaryTextColor)
                            .font(.system(size: 13, weight: .semibold))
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

struct PremiumStepper: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double
    let theme: ReaderTheme
    var icon: String
    
    var body: some View {
        HStack {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(theme.textColor.opacity(0.8))
                    .frame(width: 24)
                
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(theme.textColor)
            }
            
            Spacer(minLength: 16)
            
            HStack(spacing: 0) {
                Button {
                    let newValue = max(range.lowerBound, value - step)
                    if newValue != value {
                        withAnimation(.snappy) { value = newValue }
                        Haptics.selection()
                    }
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 40, height: 36)
                        .contentShape(Rectangle())
                }
                .disabled(value <= range.lowerBound)
                .opacity(value <= range.lowerBound ? 0.4 : 1)
                
                Rectangle()
                    .fill(theme.textColor.opacity(0.1))
                    .frame(width: 1, height: 16)
                
                Text("\(Int(value))")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .frame(minWidth: 44)
                    .multilineTextAlignment(.center)
                    .contentTransition(.numericText(value: value))
                    .id("val-\(title)")
                
                Rectangle()
                    .fill(theme.textColor.opacity(0.1))
                    .frame(width: 1, height: 16)
                
                Button {
                    let newValue = min(range.upperBound, value + step)
                    if newValue != value {
                        withAnimation(.snappy) { value = newValue }
                        Haptics.selection()
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 40, height: 36)
                        .contentShape(Rectangle())
                }
                .disabled(value >= range.upperBound)
                .opacity(value >= range.upperBound ? 0.4 : 1)
            }
            .foregroundStyle(theme.textColor)
            .background(theme.textColor.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(theme.textColor.opacity(0.08), lineWidth: 1)
            )
        }
    }
}
