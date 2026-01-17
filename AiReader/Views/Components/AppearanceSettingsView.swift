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

// MARK: - Reading Presets

enum ReadingPreset: String, CaseIterable, Identifiable {
    case comfort = "Комфорт"
    case focus = "Фокус"
    case night = "Ночь"
    case vintage = "Винтаж"
    case minimal = "Минимализм"
    
    var id: String { rawValue }
    
    var icon: String {
        switch self {
        case .comfort: return "heart.fill"
        case .focus: return "eye.fill"
        case .night: return "moon.stars.fill"
        case .vintage: return "book.closed.fill"
        case .minimal: return "square.fill"
        }
    }
    
    var theme: ReaderTheme {
        switch self {
        case .comfort: return .paper
        case .focus: return .white
        case .night: return .dark
        case .vintage: return .sepia
        case .minimal: return .white
        }
    }
    
    var fontSize: Double {
        switch self {
        case .comfort: return 20
        case .focus: return 18
        case .night: return 19
        case .vintage: return 21
        case .minimal: return 17
        }
    }
    
    var font: ReaderFont {
        switch self {
        case .comfort: return .georgia
        case .focus: return .system
        case .night: return .newYork
        case .vintage: return .palatino
        case .minimal: return .system
        }
    }
    
    var lineSpacing: Double {
        switch self {
        case .comfort: return 8
        case .focus: return 5
        case .night: return 7
        case .vintage: return 10
        case .minimal: return 4
        }
    }
    
    var paragraphSpacing: Double {
        switch self {
        case .comfort: return 16
        case .focus: return 12
        case .night: return 14
        case .vintage: return 20
        case .minimal: return 10
        }
    }
    
    var description: String {
        switch self {
        case .comfort: return "Мягкие настройки для длительного чтения"
        case .focus: return "Чистый дизайн без отвлечений"
        case .night: return "Идеально для чтения в темноте"
        case .vintage: return "Классический книжный стиль"
        case .minimal: return "Компактный и современный"
        }
    }
    
    var gradient: [Color] {
        switch self {
        case .comfort: return [Color(red: 0.98, green: 0.94, blue: 0.88), Color(red: 0.95, green: 0.90, blue: 0.82)]
        case .focus: return [Color.white, Color(red: 0.97, green: 0.97, blue: 0.98)]
        case .night: return [Color(red: 0.12, green: 0.12, blue: 0.15), Color(red: 0.08, green: 0.08, blue: 0.12)]
        case .vintage: return [Color(red: 0.92, green: 0.88, blue: 0.78), Color(red: 0.88, green: 0.82, blue: 0.70)]
        case .minimal: return [Color(red: 0.98, green: 0.98, blue: 1.0), Color(red: 0.95, green: 0.96, blue: 0.98)]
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
    @State private var selectedPreset: ReadingPreset?
    @State private var showPresetApplied = false
    
    private let themes = ReaderTheme.allCases
    
    private var currentTheme: ReaderTheme {
        ReaderTheme(rawValue: themeName) ?? .paper
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Tab selector
                tabSelector
                    .padding(.horizontal)
                    .padding(.top, 8)
                
                // Live preview (always visible)
                livePreviewCard
                    .padding(.horizontal)
                    .padding(.top, 16)
                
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
                .animation(.easeInOut(duration: 0.25), value: selectedTab)
            }
            .background(Color(uiColor: .systemGroupedBackground))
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
            .overlay(alignment: .top) {
                if showPresetApplied {
                    presetAppliedBanner
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
        }
    }
    
    // MARK: - Tab Selector
    
    private var tabSelector: some View {
        HStack(spacing: 4) {
            ForEach(SettingsTab.allCases) { tab in
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        selectedTab = tab
                    }
                    Haptics.selection()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 12, weight: .semibold))
                        Text(tab.rawValue)
                            .font(.subheadline.weight(.medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(selectedTab == tab ? Color(uiColor: .systemBackground) : .clear)
                    .foregroundStyle(selectedTab == tab ? .primary : .secondary)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: selectedTab == tab ? .black.opacity(0.06) : .clear, radius: 3, y: 1)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Color(uiColor: .tertiarySystemFill))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Live Preview

private extension AppearanceSettingsView {
    
    var livePreviewCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Book-like header
            HStack {
                Circle()
                    .fill(currentTheme.tintColor.opacity(0.3))
                    .frame(width: 5, height: 5)
                
                Text("Глава 1")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(currentTheme.textColor.opacity(0.5))
                
                Spacer()
                
                Text("12%")
                    .font(.caption2.weight(.medium).monospacedDigit())
                    .foregroundStyle(currentTheme.textColor.opacity(0.4))
            }
            .padding(.bottom, 8)
            
            // Sample text
            VStack(alignment: .leading, spacing: CGFloat(lineSpacing) * 0.4) {
                Text("Пример текста")
                    .font(.custom(fontDesign.fontFamily ?? "Georgia", size: fontSize * 0.7))
                    .fontWeight(.semibold)
                    .fontDesign(fontDesign.design)
                    .foregroundStyle(currentTheme.textColor)
                
                Text("Здесь вы видите как будет выглядеть текст с текущими настройками.")
                    .font(.custom(fontDesign.fontFamily ?? "Georgia", size: fontSize * 0.6))
                    .fontDesign(fontDesign.design)
                    .foregroundStyle(currentTheme.textColor.opacity(0.85))
                    .lineSpacing(CGFloat(lineSpacing) * 0.3)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(currentTheme.backgroundColor)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(currentTheme.textColor.opacity(0.08), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: themeName)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: fontSize)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: fontDesign)
    }
}

// MARK: - Appearance Tab

private extension AppearanceSettingsView {
    
    var appearanceTab: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Presets
                presetsSection
                
                // Themes
                themeSection
                
                // Reading mode
                modeSection
            }
            .padding(.horizontal)
            .padding(.vertical, 16)
        }
    }
    
    var presetsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Быстрые пресеты", icon: "wand.and.stars")
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(ReadingPreset.allCases) { preset in
                        presetCard(preset)
                    }
                }
                .padding(.horizontal, 2)
                .padding(.vertical, 4)
            }
        }
    }
    
    func presetCard(_ preset: ReadingPreset) -> some View {
        let isSelected = selectedPreset == preset && isCurrentMatchingPreset(preset)
        
        return Button {
            applyPreset(preset)
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: preset.gradient,
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 42, height: 42)
                        .shadow(color: preset.gradient.first?.opacity(0.3) ?? .clear, radius: 4, y: 2)
                    
                    Image(systemName: preset.icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(preset.theme.textColor)
                }
                
                Text(preset.rawValue)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .frame(width: 70)
            .padding(.vertical, 12)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isSelected ? Color.blue.opacity(0.1) : Color(uiColor: .secondarySystemGroupedBackground))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(isSelected ? Color.blue.opacity(0.4) : .clear, lineWidth: 2)
                    }
            }
        }
        .buttonStyle(.plain)
        .scaleEffect(isSelected ? 1.03 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isSelected)
    }
    
    var themeSection: some View {
        SettingsCard(title: "Тема", icon: "paintpalette.fill") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                ForEach(themes) { theme in
                    themeButton(theme)
                }
            }
        }
    }
    
    var modeSection: some View {
        SettingsCard(title: "Режим чтения", icon: "book.pages") {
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
                .background(Color(uiColor: .tertiarySystemFill))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                
                Text(isPagedMode ? "Листайте влево и вправо" : "Прокрутка вверх и вниз")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
        SettingsCard(title: "Шрифт", icon: "textformat") {
            LazyVGrid(columns: [
                GridItem(.flexible(), spacing: 8),
                GridItem(.flexible(), spacing: 8),
                GridItem(.flexible(), spacing: 8)
            ], spacing: 8) {
                ForEach(ReaderFont.allCases) { font in
                    fontButton(font)
                }
            }
        }
    }
    
    var fontSizeSection: some View {
        SettingsCard(title: "Размер шрифта", icon: "textformat.size") {
            VStack(spacing: 14) {
                // Stepper
                HStack {
                    Text("\(Int(fontSize)) pt")
                        .font(.title2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                    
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
                            .fill(Color(uiColor: .tertiarySystemFill))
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
                .background(Color(uiColor: .tertiarySystemFill))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }
    
    var spacingSection: some View {
        SettingsCard(title: "Интервалы", icon: "arrow.up.and.down.text.horizontal") {
            VStack(spacing: 16) {
                // Line spacing
                VStack(spacing: 10) {
                    SettingsStepper(
                        title: "Межстрочный",
                        value: $lineSpacing,
                        range: 0...20,
                        step: 1,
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
                .frame(width: 36, height: 36)
                .background(Color(uiColor: .tertiarySystemFill))
                .clipShape(Circle())
        }
        .buttonRepeatBehavior(.enabled)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.35 : 1)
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
        SettingsCard(title: "Язык перевода", icon: "text.bubble.fill") {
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
                        .foregroundStyle(.primary)
                    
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
        SettingsCard(title: "Режим отображения", icon: "globe") {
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
                        .foregroundStyle(.primary)
                    
                    Text(descriptionFor(mode))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.blue)
                }
            }
            .padding(12)
            .background(isSelected ? Color.blue.opacity(0.08) : Color(uiColor: .tertiarySystemFill))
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
        SettingsCard(title: "Кэш переводов", icon: "externaldrive") {
            VStack(spacing: 12) {
                HStack {
                    Image(systemName: "info.circle")
                        .foregroundStyle(.secondary)
                    Text("Переводы сохраняются для быстрого доступа")
                        .font(.caption)
                        .foregroundStyle(.secondary)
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
    
    func isCurrentMatchingPreset(_ preset: ReadingPreset) -> Bool {
        themeName == preset.theme.rawValue &&
        fontSize == preset.fontSize &&
        fontDesign == preset.font &&
        lineSpacing == preset.lineSpacing &&
        paragraphSpacing == preset.paragraphSpacing
    }
    
    func applyPreset(_ preset: ReadingPreset) {
        Haptics.medium()
        
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
            selectedPreset = preset
            themeName = preset.theme.rawValue
            fontSize = preset.fontSize
            fontDesign = preset.font
            lineSpacing = preset.lineSpacing
            paragraphSpacing = preset.paragraphSpacing
        }
        
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            showPresetApplied = true
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation(.easeOut(duration: 0.3)) {
                showPresetApplied = false
            }
        }
    }
    
    var presetAppliedBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            
            Text("«\(selectedPreset?.rawValue ?? "")» применён")
                .font(.subheadline.weight(.medium))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
        .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
        .padding(.top, 60)
    }
    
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
                selectedPreset = nil
            }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(theme.backgroundColor)
                        .frame(width: 40, height: 40)
                        .shadow(color: .black.opacity(0.1), radius: 3, y: 1)
                        .overlay {
                            Circle()
                                .strokeBorder(
                                    isSelected ? Color.blue : theme.textColor.opacity(0.1),
                                    lineWidth: isSelected ? 2 : 1
                                )
                        }
                    
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(theme.textColor)
                    } else {
                        Text("Aa")
                            .font(.system(size: 11, weight: .medium, design: .serif))
                            .foregroundColor(theme.textColor.opacity(0.7))
                    }
                }
                
                Text(theme.rawValue.capitalized)
                    .font(.caption2.weight(isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? .primary : .secondary)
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
            .background(isSelected ? Color(uiColor: .systemBackground) : .clear)
            .foregroundStyle(isSelected ? .primary : .secondary)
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
                selectedPreset = nil
            }
        } label: {
            VStack(spacing: 6) {
                Text("Aa")
                    .font(.custom(font.fontFamily ?? (font == .system ? ".AppleSystemUIFont" : "NewYork-Regular"), size: 22))
                    .fontWeight(font == .system ? .regular : .medium)
                    .fontDesign(font.design)
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .frame(height: 28)
                
                Text(font.displayName)
                    .font(.caption2.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .tertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? Color.blue.opacity(0.1) : Color(uiColor: .tertiarySystemFill))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(isSelected ? Color.blue.opacity(0.4) : .clear, lineWidth: 1.5)
                    }
            }
        }
        .buttonStyle(.plain)
        .scaleEffect(isSelected ? 1.02 : 1.0)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isSelected)
    }
}

// MARK: - Helper Views

struct SettingsCard<Content: View>: View {
    var title: String?
    var icon: String?
    @ViewBuilder let content: Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let title {
                HStack(spacing: 6) {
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
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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
                    .frame(width: 22)
            }
            
            Text(title)
                .font(.body)
                .foregroundStyle(.primary)
            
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
