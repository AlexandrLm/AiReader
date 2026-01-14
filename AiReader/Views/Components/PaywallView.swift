import SwiftUI

struct PaywallView: View {
    @Environment(\.dismiss) var dismiss
    @StateObject private var licenseService = LicenseService.shared
    @State private var inputKey: String = ""
    @State private var errorMessage: String? = nil
    @State private var isChecking: Bool = false
    
    var body: some View {
        ZStack {
            // Neutral Background
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Header Image
                VStack(spacing: 24) {
                    Circle()
                        .fill(Color.blue.opacity(0.1))
                        .frame(width: 100, height: 100)
                        .overlay(
                            Image(systemName: "key.icloud.fill")
                                .font(.system(size: 40))
                                .foregroundStyle(.blue)
                        )
                        .padding(.top, 40)
                    
                    VStack(spacing: 8) {
                        Text("Авторизация")
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundColor(.primary)
                        
                        Text("Подключение AI-сервиса")
                            .font(.body)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.bottom, 40)
                
                // Form Fields
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Для использования функций нейросетевого перевода требуется активный ключ доступа Rune Cloud. Если у вас уже есть ключ, введите его ниже.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.bottom, 16)
                    
                    TextField("XXXX-XXXX", text: $inputKey)
                        .font(.system(.body, design: .monospaced))
                        .padding()
                        .background(Color(uiColor: .secondarySystemGroupedBackground))
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                        )
                        .autocapitalization(.allCharacters)
                        .disableAutocorrection(true)
                    
                    if let error = errorMessage {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text(error)
                        }
                        .font(.caption)
                        .foregroundColor(.red)
                    }
                    
                    Button(action: activateKey) {
                        HStack {
                            if isChecking {
                                ProgressView()
                                    .tint(.white)
                                    .padding(.trailing, 8)
                            }
                            Text("Активировать")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(inputKey.isEmpty ? Color.gray.opacity(0.3) : Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                    }
                    .disabled(inputKey.isEmpty || isChecking)
                }
                .padding(.horizontal, 24)
                
                Spacer()
                
                // Safe Footer
                VStack(spacing: 16) {
                    Button("Где найти ключ?") {
                        if let url = URL(string: "https://t.me/RuneReader_bot") {
                            UIApplication.shared.open(url)
                        }
                    }
                    .font(.footnote)
                    .foregroundColor(.blue)
                }
                .padding(.bottom, 24)
            }
            .padding(.top)
        }
    }
    
    private func activateKey() {
        isChecking = true
        errorMessage = nil
        
        Task {
            do {
                let success = try await licenseService.activate(key: inputKey)
                await MainActor.run {
                    if success {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        dismiss()
                    } else {
                        errorMessage = "Не удалось активировать ключ"
                        UINotificationFeedbackGenerator().notificationOccurred(.error)
                    }
                    isChecking = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                    isChecking = false
                }
            }
        }
    }
}

#Preview {
    PaywallView()
}
