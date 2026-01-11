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
    
    @State private var fontPickerExpanded = false
    @Namespace private var fontAnimation
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 20) {
                        // Theme Section
                        themeSection
                        
                        // Mode Section
                        modeSection
                        
                        // Typography Section - Expanded Font Picker
                        typographySection
                        
                        // Layout Section
                        layoutSection
                        
                        // Translation Section
                        translationSection
                    }
                    .padding(.horizontal)
                    .padding(.top, 16)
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
            sectionHeader("Тема", icon: "paintpalette")
            
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(themes) { theme in
                        themeButton(theme)
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 6)
            }
        }
    }
    
    private var modeSection: some View {
        SettingsCard {
            HStack(spacing: 0) {
                modeButton(title: "Страницы", icon: "book.pages", isSelected: isPagedMode) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        isPagedMode = true
                    }
                    Haptics.selection()
                }
                
                modeButton(title: "Свиток", icon: "scroll", isSelected: !isPagedMode) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        isPagedMode = false
                    }
                    Haptics.selection()
                }
            }
            .padding(4)
            .background(Color(uiColor: .tertiarySystemFill))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
    
    private func modeButton(title: String, icon: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.medium)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(isSelected ? Color(uiColor: .systemBackground) : Color.clear)
            .foregroundStyle(isSelected ? .primary : .secondary)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .shadow(color: isSelected ? Color.black.opacity(0.06) : .clear, radius: 3, y: 1)
        }
        .buttonStyle(.plain)
    }
    
    private var typographySection: some View {
        VStack(spacing: 16) {
            // Font Picker Card
            SettingsCard(title: "Шрифт", icon: "textformat") {
                VStack(spacing: 16) {
                    // Font Grid - 7 beautiful fonts
                    fontPickerGrid
                    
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
    }
    
    private var fontPickerGrid: some View {
        LazyVGrid(columns: [
            GridItem(.flexible()),
            GridItem(.flexible()),
            GridItem(.flexible())
        ], spacing: 10) {
            ForEach(ReaderFont.allCases) { font in
                fontButton(font)
            }
        }
    }
    
    private func fontButton(_ font: ReaderFont) -> some View {
        let isSelected = fontDesign == font
        
        return Button {
            Haptics.light()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                fontDesign = font
            }
        } label: {
            VStack(spacing: 6) {
                // Font Preview
                Text("Aa")
                    .font(.custom(font.fontFamily ?? (font == .system ? ".AppleSystemUIFont" : "NewYork-Regular"), size: 22))
                    .fontWeight(font == .system ? .regular : .medium)
                    .fontDesign(font.design)
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .frame(height: 30)
                
                // Font Name
                Text(font.displayName)
                    .font(.caption2)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(isSelected ? .primary : .tertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, 8)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? Color.blue.opacity(0.12) : Color(uiColor: .tertiarySystemFill))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(isSelected ? Color.blue.opacity(0.5) : Color.clear, lineWidth: 1.5)
                    }
            }
        }
        .buttonStyle(.plain)
        .scaleEffect(isSelected ? 1.02 : 1.0)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isSelected)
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
    
    private func sectionHeader(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(.secondary)
            .padding(.leading, 4)
    }
    
    private func themeButton(_ theme: ReaderTheme) -> some View {
        let isSelected = themeName == theme.rawValue
        
        return Button {
            Haptics.light()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                themeName = theme.rawValue
            }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(theme.backgroundColor)
                        .frame(width: 46, height: 46)
                        .shadow(color: Color.black.opacity(0.08), radius: 3, x: 0, y: 1)
                        .overlay {
                            Circle()
                                .strokeBorder(isSelected ? Color.blue : Color.gray.opacity(0.15), lineWidth: isSelected ? 2.5 : 1)
                        }
                    
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(theme.textColor)
                    } else {
                        Text("Aa")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(theme.textColor.opacity(0.7))
                    }
                }
                
                Text(theme.rawValue.capitalized)
                    .font(.caption2)
                    .foregroundColor(isSelected ? .primary : .secondary)
                    .fontWeight(isSelected ? .semibold : .regular)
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
        VStack(alignment: .leading, spacing: 14) {
            if let title = title {
                HStack(spacing: 8) {
                    if let icon = icon {
                        Image(systemName: icon)
                            .foregroundStyle(.blue)
                            .font(.subheadline.weight(.semibold))
                    }
                    Text(title)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                }
            }
            
            content
        }
        .padding(18)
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
            if let icon = icon {
                Image(systemName: icon)
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
            }
            
            Text(title)
                .font(.body)
                .foregroundStyle(.primary)
            
            Spacer()
            
            HStack(spacing: 10) {
                Button {
                    updateValue(-step)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 32, height: 32)
                        .background(Color(uiColor: .tertiarySystemFill))
                        .clipShape(Circle())
                }
                .buttonRepeatBehavior(.enabled)
                .disabled(value <= range.lowerBound)
                .opacity(value <= range.lowerBound ? 0.4 : 1)
                
                Text("\(Int(value))")
                    .font(.body.monospacedDigit())
                    .fontWeight(.semibold)
                    .frame(width: 32)
                    .multilineTextAlignment(.center)
                
                Button {
                    updateValue(step)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 32, height: 32)
                        .background(Color(uiColor: .tertiarySystemFill))
                        .clipShape(Circle())
                }
                .buttonRepeatBehavior(.enabled)
                .disabled(value >= range.upperBound)
                .opacity(value >= range.upperBound ? 0.4 : 1)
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
