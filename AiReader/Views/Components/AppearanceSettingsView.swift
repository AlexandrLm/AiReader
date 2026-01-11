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
    

    
    @State private var selectedSection: SettingsSection = .reading
    
    var onClearTranslations: () -> Void
    
    enum SettingsSection: String, CaseIterable {
        case reading = "Чтение"
        case appearance = "Вид"
        case translation = "AI"
    }
    

    
    let themes = ReaderTheme.allCases
    
    var body: some View {
        NavigationView {
            ZStack {
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 20) {
                        sectionPicker
                            .padding(.top, 8)
                        
                        switch selectedSection {
                        case .reading:
                            readingSection
                        case .appearance:
                            appearanceSection
                        case .translation:
                            translationSection
                        }
                    }
                    .padding(.horizontal)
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
    
    private var sectionPicker: some View {
        HStack(spacing: 0) {
            ForEach(SettingsSection.allCases, id: \.rawValue) { section in
                Button {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                        selectedSection = section
                    }
                } label: {
                    Text(section.rawValue)
                        .font(.subheadline)
                        .fontWeight(selectedSection == section ? .semibold : .medium)
                        .foregroundColor(selectedSection == section ? .white : .secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background {
                            if selectedSection == section {
                                Capsule()
                                    .fill(Color.blue)
                            }
                        }
                }
            }
        }
        .padding(4)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(Capsule())
    }
    
    private var readingSection: some View {
        VStack(spacing: 16) {
            SettingsCard(title: "Режим чтения", icon: "book.pages") {
                Picker("Режим", selection: $isPagedMode) {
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
            
            SettingsCard(title: "Шрифт", icon: "textformat") {
                VStack(spacing: 16) {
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
                    
                    SettingsStepper(
                        title: "Размер",
                        value: $fontSize,
                        range: 12...48,
                        step: 1
                    )
                }
            }
            
            SettingsCard(title: "Отступы", icon: "text.alignleft") {
                VStack(spacing: 16) {
                    SettingsStepper(
                        title: "Строки",
                        value: $lineSpacing,
                        range: 0...20,
                        step: 1,
                        icon: "arrow.up.and.down.text.horizontal"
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
        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                 removal: .move(edge: .leading).combined(with: .opacity)))
    }
    
    private var appearanceSection: some View {
        VStack(spacing: 16) {
            SettingsCard(title: "Цветовая тема", icon: "paintpalette") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 50))], spacing: 12) {
                    ForEach(themes) { theme in
                        themeButton(theme)
                    }
                }
            }
            
            SettingsCard(title: "Предпросмотр", icon: "eye") {
                let currentTheme = ReaderTheme(rawValue: themeName) ?? .paper
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("Пример текста")
                        .font(.system(size: fontSize, design: fontDesign.design == .serif ? .serif : .default))
                        .foregroundColor(currentTheme.textColor)
                    
                    Text("The quick brown fox jumps over the lazy dog. Съешь же ещё этих мягких французских булок.")
                        .font(.system(size: fontSize * 0.8, design: fontDesign.design == .serif ? .serif : .default))
                        .foregroundColor(currentTheme.textColor.opacity(0.8))
                        .lineSpacing(lineSpacing)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(currentTheme.backgroundColor)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                 removal: .move(edge: .leading).combined(with: .opacity)))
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
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                
                Spacer()
                
                HStack(spacing: 0) {
                    Button {
                        updateValue(-step)
                    } label: {
                        Image(systemName: "minus")
                            .frame(width: 40, height: 32)
                            .background(Color(uiColor: .tertiarySystemFill))
                    }
                    .disabled(value <= range.lowerBound)
                    
                    Text("\(Int(value))")
                        .font(.subheadline.monospacedDigit())
                        .frame(width: 44)
                        .background(Color(uiColor: .tertiarySystemFill))
                        .frame(maxHeight: 32)
                    
                    Button {
                        updateValue(step)
                    } label: {
                        Image(systemName: "plus")
                            .frame(width: 40, height: 32)
                            .background(Color(uiColor: .tertiarySystemFill))
                    }
                    .disabled(value >= range.upperBound)
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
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
    
    private func themeButton(_ theme: ReaderTheme) -> some View {
        let isSelected = themeName == theme.rawValue
        
        return Button {
            Haptics.light()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                themeName = theme.rawValue
            }
        } label: {
            ZStack {
                Circle()
                    .fill(theme.backgroundColor)
                    .frame(width: 44, height: 44)
                    .overlay(
                        Circle()
                            .stroke(isSelected ? Color.blue : Color.gray.opacity(0.3), lineWidth: isSelected ? 3 : 1)
                    )
                
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(theme.textColor)
                }
            }
        }
        .scaleEffect(isSelected ? 1.1 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isSelected)
    }
    
    private var translationSection: some View {
        VStack(spacing: 16) {
            SettingsCard(title: "Настройки", icon: "gearshape") {
                VStack(spacing: 12) {
                    Toggle(isOn: $parallelMode) {
                        Label("Параллельный режим", systemImage: "doc.on.doc")
                            .font(.subheadline)
                    }
                    .onChange(of: parallelMode) { _, _ in
                        Haptics.light()
                    }
                    
                    Divider()
                    
                    Button(role: .destructive) {
                        Haptics.warning()
                        onClearTranslations()
                    } label: {
                        Label("Сбросить все переводы", systemImage: "trash")
                            .font(.subheadline)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                 removal: .move(edge: .leading).combined(with: .opacity)))
    }
    

}

struct SettingsCard<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
            
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
