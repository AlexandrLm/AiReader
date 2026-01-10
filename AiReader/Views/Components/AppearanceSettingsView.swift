//
//  AppearanceSettingsView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import SwiftUI

struct AppearanceSettingsView: View {
    @Binding var themeName: String
    @Binding var fontSize: Double
    @Binding var fontDesign: ReaderFont
    @Binding var lineSpacing: Double
    @Binding var paragraphSpacing: Double
    @Binding var parallelMode: Bool
    @Binding var apiKey: String
    @Binding var modelId: String
    
    @Binding var isPagedMode: Bool
    
    // MARK: - Local State (NEW)
    @State private var apiKeyStatus: ApiKeyStatus = .empty
    
    var onClearTranslations: () -> Void
    
    // MARK: - API Key Validation Status
    enum ApiKeyStatus {
        case empty
        case valid
        case invalid
        
        var message: String? {
            switch self {
            case .empty: return nil
            case .valid: return "✓ Ключ сохранен"
            case .invalid: return "⚠️ Неверный формат"
            }
        }
        
        var color: Color {
            switch self {
            case .empty: return .clear
            case .valid: return .green
            case .invalid: return .orange
            }
        }
    }
    
    let themes = ReaderTheme.allCases
    
    let models = [
        ("nex-agi/deepseek-v3.1-nex-n1:free", "DeepSeek V3.1 Nex (Бесплатно)"),
        ("xiaomi/mimo-v2-flash:free", "Xiaomi Mimo (Бесплатно)"),
        ("z-ai/glm-4.5-air:free", "GLM 4.5 Air (Бесплатно)"),
        ("tngtech/deepseek-r1t2-chimera:free", "DeepSeek R1 Chimera (Бесплатно)"),
        ("deepseek/deepseek-r1-0528:free", "DeepSeek R1 (Бесплатно)")
    ]
    
    var body: some View {
        NavigationView {
             Form {
                Section(header: Text("Режим чтения")) {
                    Picker("Режим", selection: $isPagedMode) {
                        Text("Страницы").tag(true)
                        Text("Свиток").tag(false)
                    }
                    .pickerStyle(.segmented)
                }
                 
                Section(header: Text("Оформление текста")) {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Image(systemName: "textformat.size")
                                .foregroundStyle(.blue)
                            Slider(value: $fontSize, in: 14...36, step: 1)
                            Text("\(Int(fontSize))")
                                .font(.caption.monospacedDigit())
                        }
                        
                        Picker("Шрифт", selection: $fontDesign) {
                            ForEach(ReaderFont.allCases) { font in
                                Text(font.rawValue).tag(font)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(.vertical, 8)
                }
                 
                Section(header: Text("Отступы")) {
                    HStack {
                        Image(systemName: "arrow.up.and.down.text.horizontal")
                        Slider(value: $lineSpacing, in: 0...16, step: 1)
                    }
                    HStack {
                        Image(systemName: "paragraphsign")
                        Slider(value: $paragraphSpacing, in: 4...40, step: 2)
                    }
                }
                
                Section(header: Text("Тема")) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 16) {
                            ForEach(themes) { theme in
                                Circle()
                                    .fill(theme.backgroundColor)
                                    .frame(width: 44, height: 44)
                                    .overlay(
                                        Circle()
                                            .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                                    )
                                    .overlay(
                                        Image(systemName: "checkmark")
                                            .font(.headline)
                                            .foregroundColor(theme.textColor)
                                            .opacity(themeName == theme.rawValue ? 1 : 0)
                                    )
                                    .onTapGesture {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        withAnimation { themeName = theme.rawValue }
                                    }
                            }
                        }
                        .padding(.vertical, 8)
                    }
                }
                
                Section(header: Text("AI Переводчик")) {
                    Toggle(isOn: $parallelMode) {
                        Label("Параллельный режим", systemImage: "doc.on.doc")
                    }
                    
                    Picker("Модель", selection: $modelId) {
                        ForEach(models, id: \.0) { id, name in
                            Text(name).tag(id)
                        }
                    }
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("OpenRouter API Key")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        
                        SecureField("sk-or-...", text: $apiKey)
                            .textContentType(.password)
                            .onChange(of: apiKey) { _, newValue in
                                validateApiKey(newValue)
                            }
                        
                        // Validation feedback (NEW)
                        if let message = apiKeyStatus.message {
                            Text(message)
                                .font(.caption)
                                .foregroundColor(apiKeyStatus.color)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .animation(.easeInOut(duration: 0.2), value: apiKeyStatus.message)
                    
                    if modelId.contains("free") {
                         Text("Бесплатный лимит может быть ограничен.")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                    
                    Button(role: .destructive) {
                        onClearTranslations()
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    } label: {
                        Label("Сбросить переводы", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
    
    // MARK: - Validation (NEW)
    private func validateApiKey(_ key: String) {
        if key.isEmpty {
            apiKeyStatus = .empty
        } else if key.hasPrefix("sk-or-") && key.count > 15 {
            apiKeyStatus = .valid
            // Auto-hide success message after 2 seconds
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                if apiKeyStatus == .valid {
                    withAnimation {
                        apiKeyStatus = .empty
                    }
                }
            }
        } else {
            apiKeyStatus = .invalid
        }
    }
}
