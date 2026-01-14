import SwiftUI

struct LicenseSettingsView: View {
    @StateObject private var licenseService = LicenseService.shared
    @State private var showingPaywall = false
    
    var body: some View {
        Form {
            Section(header: Text("Статус")) {
                HStack {
                    Text("Лицензия")
                    Spacer()
                    if licenseService.isPro {
                        Label("Активна", systemImage: "checkmark.circle.fill")
                            .foregroundColor(.green)
                    } else {
                        Label("Не активна", systemImage: "xmark.circle.fill")
                            .foregroundColor(.gray)
                    }
                }
                

                
                if let expirationDate = licenseService.expirationDate {
                    HStack {
                        Text("Действует до")
                        Spacer()
                        Text(expirationDate.formatted(date: .long, time: .omitted))
                            .foregroundColor(.secondary)
                    }
                }
                
                if let key = licenseService.licenseKey {
                    HStack {
                        Text("Ключ доступа")
                        Spacer()
                        Text(maskedKey(key))
                            .foregroundColor(.secondary)
                            .font(.system(.body, design: .monospaced))
                    }
                }
            }
            
            Section {
                if licenseService.isPro {
                    Button(role: .destructive) {
                        licenseService.removeKey()
                    } label: {
                        Text("Удалить ключ")
                    }
                } else {
                    Button {
                        showingPaywall = true
                    } label: {
                        Text("Ввести ключ доступа")
                            .foregroundColor(.blue)
                    }
                }
            } footer: {
                if !licenseService.isPro {
                    Text("Для доступа к AI-функциям требуется авторизация корпоративным ключом.")
                }
            }
            
            if !licenseService.isPro {
                Section {
                    Button("Управление аккаунтом") {
                        if let url = URL(string: "https://t.me/AiReaderBot") {
                            UIApplication.shared.open(url)
                        }
                    }
                }
            }
        }
        .navigationTitle("Авторизация")
        .sheet(isPresented: $showingPaywall) {
            PaywallView()
        }
    }
    
    private func maskedKey(_ key: String) -> String {
        guard key.count > 8 else { return key }
        let prefix = key.prefix(4)
        let suffix = key.suffix(4)
        return "\(prefix)...\(suffix)"
    }
}

#Preview {
    LicenseSettingsView()
}
