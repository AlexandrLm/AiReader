import SwiftUI

struct PaywallView: View {
    @Environment(\.dismiss) var dismiss
    @StateObject private var licenseService = LicenseService.shared
    @State private var inputKey: String = ""
    @State private var errorMessage: String? = nil
    @State private var isChecking: Bool = false
    @State private var appearAnimation: Bool = false
    
    // Gradient colors for a premium look
    let gradientColors = [
        Color(red: 0.02, green: 0.02, blue: 0.05),
        Color(red: 0.05, green: 0.05, blue: 0.15)
    ]
    
    var body: some View {
        ZStack {
            // Premium animated background
            GeometryReader { proxy in
                LinearGradient(colors: gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
                    .overlay(
                        ZStack {
                            Circle()
                                .fill(Color.blue.opacity(0.1))
                                .blur(radius: 80)
                                .frame(width: 300, height: 300)
                                .offset(x: -100, y: -150)
                            
                            Circle()
                                .fill(Color.purple.opacity(0.1))
                                .blur(radius: 80)
                                .frame(width: 250, height: 250)
                                .offset(x: 100, y: 150)
                        }
                    )
            }
            
            VStack(spacing: 0) {
                // Drag indicator for clear modal affordance
                Capsule()
                    .fill(Color.white.opacity(0.2))
                    .frame(width: 40, height: 4)
                    .padding(.top, 12)
                    .padding(.bottom, 20)
                
                ScrollView {
                    VStack(spacing: 40) {
                        // Logo/Icon Section
                        VStack(spacing: 20) {
                            ZStack {
                                Circle()
                                    .fill(
                                        LinearGradient(colors: [.blue.opacity(0.2), .purple.opacity(0.2)], startPoint: .topLeading, endPoint: .bottomTrailing)
                                    )
                                    .frame(width: 110, height: 110)
                                    .background(
                                        Circle()
                                            .stroke(LinearGradient(colors: [.blue.opacity(0.4), .purple.opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                                    )
                                    .shadow(color: .blue.opacity(0.15), radius: 20, x: 0, y: 10)
                                
                                Image(systemName: "key.icloud.fill")
                                    .font(.system(size: 48))
                                    .symbolRenderingMode(.hierarchical)
                                    .foregroundStyle(
                                        LinearGradient(colors: [.white, .blue.opacity(0.8)], startPoint: .top, endPoint: .bottom)
                                    )
                            }
                            .scaleEffect(appearAnimation ? 1 : 0.8)
                            .opacity(appearAnimation ? 1 : 0)
                            .animation(.spring(response: 0.6, dampingFraction: 0.7), value: appearAnimation)
                            
                            VStack(spacing: 12) {
                                Text("Активация Rune")
                                    .font(.system(size: 28, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                
                                Text("Вставьте ключ доступа, чтобы разблокировать все возможности нейросетевого перевода.")
                                    .font(.system(size: 16, weight: .regular))
                                    .foregroundStyle(.white.opacity(0.7))
                                    .multilineTextAlignment(.center)
                                    .lineSpacing(4)
                            }
                            .offset(y: appearAnimation ? 0 : 20)
                            .opacity(appearAnimation ? 1 : 0)
                            .animation(.easeOut(duration: 0.5).delay(0.1), value: appearAnimation)
                        }
                        .padding(.top, 20)
                        
                        // Input Section
                        VStack(spacing: 24) {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("КЛЮЧ ДОСТУПА")
                                    .font(.caption)
                                    .fontWeight(.bold)
                                    .foregroundStyle(.white.opacity(0.5))
                                    .padding(.leading, 4)
                                
                                HStack(spacing: 12) {
                                    Image(systemName: "key")
                                        .foregroundColor(.white.opacity(0.4))
                                    
                                    TextField("", text: $inputKey, prompt: Text("XXXX-XXXX-XXXX").foregroundColor(.white.opacity(0.3)))
                                        .font(.system(.body, design: .monospaced))
                                        .foregroundColor(.white)
                                        .autocapitalization(.allCharacters)
                                        .disableAutocorrection(true)
                                    
                                    // Paste Button
                                    if inputKey.isEmpty {
                                        Button(action: pasteFromClipboard) {
                                            HStack(spacing: 6) {
                                                Image(systemName: "doc.on.clipboard")
                                                Text("Вставить")
                                            }
                                            .font(.caption)
                                            .fontWeight(.medium)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .background(Color.white.opacity(0.1))
                                            .cornerRadius(8)
                                            .foregroundColor(.white)
                                        }
                                        .transition(.scale.combined(with: .opacity))
                                    } else {
                                        Button(action: { inputKey = "" }) {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundColor(.white.opacity(0.4))
                                        }
                                    }
                                }
                                .padding()
                                .background(
                                    RoundedRectangle(cornerRadius: 16)
                                        .fill(Color.white.opacity(0.05))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16)
                                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                                )
                            }
                            .offset(y: appearAnimation ? 0 : 20)
                            .opacity(appearAnimation ? 1 : 0)
                            .animation(.easeOut(duration: 0.5).delay(0.2), value: appearAnimation)
                            
                            if let error = errorMessage {
                                HStack(spacing: 8) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                    Text(error)
                                }
                                .font(.callout)
                                .foregroundColor(Color(red: 1, green: 0.4, blue: 0.4))
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.red.opacity(0.15))
                                .cornerRadius(12)
                                .transition(.move(edge: .top).combined(with: .opacity))
                            }
                            
                            Button(action: activateKey) {
                                HStack {
                                    if isChecking {
                                        ProgressView()
                                            .tint(.white)
                                            .padding(.trailing, 8)
                                    }
                                    Text(isChecking ? "Проверка..." : "Активировать")
                                        .font(.headline)
                                        .fontWeight(.bold)
                                }
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(
                                    LinearGradient(colors: inputKey.isEmpty ? [.gray.opacity(0.3)] : [.blue, .purple], startPoint: .leading, endPoint: .trailing)
                                )
                                .foregroundColor(.white)
                                .cornerRadius(16)
                                .shadow(color: inputKey.isEmpty ? .clear : .blue.opacity(0.3), radius: 10, x: 0, y: 5)
                                .opacity(inputKey.isEmpty ? 0.6 : 1)
                            }
                            .disabled(inputKey.isEmpty || isChecking)
                            .offset(y: appearAnimation ? 0 : 20)
                            .opacity(appearAnimation ? 1 : 0)
                            .animation(.easeOut(duration: 0.5).delay(0.3), value: appearAnimation)
                            
                            Button(action: openBotLink) {
                                HStack(spacing: 4) {
                                    Text("Нет ключа?")
                                        .foregroundColor(.white.opacity(0.5))
                                    Text("Получить в Telegram")
                                        .foregroundColor(.blue)
                                }
                                .font(.subheadline)
                                .fontWeight(.medium)
                            }
                            .padding(.top, 8)
                            .offset(y: appearAnimation ? 0 : 20)
                            .opacity(appearAnimation ? 1 : 0)
                            .animation(.easeOut(duration: 0.5).delay(0.4), value: appearAnimation)
                        }
                    }
                    .padding(24)
                }
            }
        }
        .onAppear {
            withAnimation {
                appearAnimation = true
            }
        }
    }
    
    // MARK: - Actions
    
    private func pasteFromClipboard() {
        if let string = UIPasteboard.general.string {
            withAnimation {
                inputKey = string.trimmingCharacters(in: .whitespacesAndNewlines)
                let generator = UISelectionFeedbackGenerator()
                generator.selectionChanged()
            }
        }
    }
    
    private func openBotLink() {
        if let url = URL(string: "https://t.me/RuneReader_bot") {
            UIApplication.shared.open(url)
        }
    }
    
    private func activateKey() {
        isChecking = true
        errorMessage = nil
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.prepare()
        generator.impactOccurred()
        
        Task {
            // Slight delay for feedback perception
            try? await Task.sleep(nanoseconds: 500_000_000)
            
            do {
                let success = try await licenseService.activate(key: inputKey)
                await MainActor.run {
                    if success {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        dismiss()
                    } else {
                        withAnimation {
                            errorMessage = "Не удалось активировать ключ. Проверьте правильность ввода."
                        }
                        UINotificationFeedbackGenerator().notificationOccurred(.error)
                    }
                    isChecking = false
                }
            } catch {
                await MainActor.run {
                    withAnimation {
                        errorMessage = error.localizedDescription
                    }
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                    isChecking = false
                }
            }
        }
    }
}

#Preview {
    PaywallView()
        .preferredColorScheme(.dark)
}
