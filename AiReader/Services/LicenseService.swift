import Foundation
import Security
import Combine
import os
import UserNotifications

/// Service responsible for managing the Pro access license key.
/// Handles storage in Keychain (secure local) and iCloud (sync).
@MainActor
class LicenseService: ObservableObject {
    static let shared = LicenseService()
    
    @Published private(set) var licenseKey: String?
    @Published private(set) var isPro: Bool = false
    @Published private(set) var expirationDate: Date?
    
    private let keychainAccount = "AiReaderLicenseKey"
    private let iCloudKey = "AiReaderLicenseKey_iCloud"
    private let expirationDateKey = "AiReaderLicenseExpirationDate"
    
    /// Returns the iCloud KVS store if available (entitlement configured), nil otherwise.
    private var iCloudStore: NSUbiquitousKeyValueStore? {
        // Check if iCloud is available by attempting to access the store
        // If the entitlement is missing, this will log a warning but won't crash
        let store = NSUbiquitousKeyValueStore.default
        // Simple availability check - if we can synchronize without issues, it's available
        return store
    }
    
    // MARK: - Static Formatters
    
    private static let iso8601WithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    
    private static let iso8601Standard: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
    
    private static let pythonDefaultFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSSSS"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        return f
    }()
    
    private static let threeDigitFractionalFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSS"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        return f
    }()
    
    private static let simpleSQLFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        return f
    }()
    
    private static let truncatedISOFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        return f
    }()
    
    /// Flag to track if iCloud KVS is actually working
    private var isCloudAvailable: Bool = false
    
    private init() {
        // Load initially from Keychain, then check iCloud
        self.loadFromKeychain()
        self.loadExpirationDate()
        
        // Try to set up iCloud sync (will gracefully fail if entitlement missing)
        setupCloudSync()
    }
    
    private func setupCloudSync() {
        // Attempt to synchronize - this will silently fail if entitlement is missing
        let synchronized = NSUbiquitousKeyValueStore.default.synchronize()
        isCloudAvailable = synchronized
        
        if isCloudAvailable {
            // Listen for iCloud changes only if available
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(iCloudStoreDidChange),
                name: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                object: NSUbiquitousKeyValueStore.default
            )
            self.checkForCloudKey()
            Log.license.info("iCloud sync enabled")
        } else {
            Log.license.info("iCloud sync unavailable (entitlement missing or iCloud disabled)")
        }
    }
    
    // MARK: - Public API
    
    /// The unique device identifier used for license binding.
    var deviceId: String {
        if let stored = UserDefaults.standard.string(forKey: "AiReaderDeviceId") {
            return stored
        }
        let newId = UUID().uuidString
        UserDefaults.standard.set(newId, forKey: "AiReaderDeviceId")
        return newId
    }
    
    
    // MARK: - Notifications & Helpers
    
    var daysRemaining: Int? {
        guard let expiration = expirationDate else { return nil }
        let calendar = Calendar.current
        let components = calendar.dateComponents([.day], from: Date(), to: expiration)
        return components.day
    }
    
    func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if let error = error {
                Log.license.error("Notification permission error: \(error.localizedDescription)")
            }
        }
    }
    
    private func scheduleExpirationNotifications(for expiration: Date) {
        // Clear existing to avoid duplicates
        cancelNotifications()
        
        let calendar = Calendar.current
        let now = Date()
        
        // Schedule for 3 days before
        if let threeDaysBefore = calendar.date(byAdding: .day, value: -3, to: expiration), threeDaysBefore > now {
            scheduleNotification(at: threeDaysBefore, title: "Истекает подписка", body: "Ваша лицензия истекает через 3 дня. Продлите доступ, чтобы сохранить AI-функции.")
        }
        
        // Schedule for 1 day before
        if let oneDayBefore = calendar.date(byAdding: .day, value: -1, to: expiration), oneDayBefore > now {
            scheduleNotification(at: oneDayBefore, title: "Подписка истекает завтра", body: "Не забудьте обновить лицензионный ключ для продолжения использования Rune Pro.")
        }
        
        // Schedule for expiration day
        if expiration > now {
            scheduleNotification(at: expiration, title: "Лицензия истекла", body: "Срок действия вашего ключа закончился. Обновите подписку в настройках.")
        }
    }
    
    private func scheduleNotification(at date: Date, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        
        let request = UNNotificationRequest(identifier: "license_expiry_\(date.timeIntervalSince1970)", content: content, trigger: trigger)
        
        UNUserNotificationCenter.current().add(request)
    }
    
    private func cancelNotifications() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    enum ActivationError: LocalizedError {
        case invalidFormat
        case networkError(String)
        case serverError(Int, String?)
        case invalidKey
        
        var errorDescription: String? {
            switch self {
            case .invalidFormat: return "Неверный формат ключа"
            case .networkError(let msg): return "Ошибка сети: \(msg)"
            case .serverError(let code, let msg): return "Ошибка сервера (\(code)): \(msg ?? "Unknown")"
            case .invalidKey: return "Ключ недействителен или заблокирован"
            }
        }
    }
    
    struct ActivationResponse: Codable {
        let status: String
        let expires_at: String?
        let message: String?
    }
    
    /// Activates the app with a given key via the proxy server.
    /// - Parameter key: The license key string.
    /// - Returns: True if activation successful.
    func activate(key: String) async throws -> Bool {
        let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else { throw ActivationError.invalidFormat }
        
        guard let url = URL(string: AppConfiguration.API.activateEndpoint) else {
            throw ActivationError.networkError("Invalid URL configuration")
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let body: [String: String] = [
            "key": trimmedKey,
            "device_id": deviceId
        ]
        
        request.httpBody = try? JSONEncoder().encode(body)
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw ActivationError.networkError("Invalid Response")
            }
            
            if !(200...299).contains(httpResponse.statusCode) {
                if httpResponse.statusCode == 403 || httpResponse.statusCode == 404 {
                    throw ActivationError.invalidKey
                }
                let errorText = String(data: data, encoding: .utf8)
                throw ActivationError.serverError(httpResponse.statusCode, errorText)
            }
            
            // Try to parse response
            let decoder = JSONDecoder()
            let activationResponse = try? decoder.decode(ActivationResponse.self, from: data)
            
            // Parse expiration date format: 2026-01-14T14:53:13.340Z
            // Parse expiration date format: 2026-01-14T14:53:13.340Z
            var newExpirationDate: Date? = nil
            if let dateString = activationResponse?.expires_at {
                 newExpirationDate = self.parseExpirationDate(dateString)
            }
            
            // Activation successful
            await MainActor.run {
                self.licenseKey = trimmedKey
                self.isPro = true
                self.expirationDate = newExpirationDate
                self.saveExpirationDate(newExpirationDate)
                self.saveToKeychain(key: trimmedKey)
                self.saveToCloud(key: trimmedKey)
                
                if let expiration = newExpirationDate {
                    self.scheduleExpirationNotifications(for: expiration)
                }
            }
            
            return true
            
        } catch let error as ActivationError {
            throw error
        } catch {
            throw ActivationError.networkError(error.localizedDescription)
        }
    }
    
    struct KeyStatusResponse: Codable {
        let is_valid: Bool
        let expires_at: String?
        let status: String?
    }
    
    /// Checks the current status of the license key from the server
    func checkStatus() async {
        guard let key = licenseKey else { return }
        
        guard var components = URLComponents(string: AppConfiguration.API.checkKeyStatusEndpoint) else { return }
        components.queryItems = [URLQueryItem(name: "key", value: key)]
        
        guard let url = components.url else { return }
        
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            
            guard let httpResponse = response as? HTTPURLResponse else { return }
            
            if httpResponse.statusCode == 200 {
                let decoder = JSONDecoder()
                if let statusResponse = try? decoder.decode(KeyStatusResponse.self, from: data) {
                    
                    var newExpirationDate: Date? = nil
                    if let dateString = statusResponse.expires_at {
                        newExpirationDate = self.parseExpirationDate(dateString)
                    }
                    
                    print("LicenseService: Checked status. Date: \(String(describing: newExpirationDate))")
                    
                    await MainActor.run {
                        self.isPro = statusResponse.is_valid
                        self.expirationDate = newExpirationDate
                        self.saveExpirationDate(newExpirationDate)
                        
                        if let expiration = newExpirationDate {
                             self.scheduleExpirationNotifications(for: expiration)
                        }
                        
                        if !statusResponse.is_valid {
                            Log.license.warning("License key is no longer valid")
                        }
                    }
                }
            } else if httpResponse.statusCode == 422 {
                // Validation error, maybe key format changed or invalid
                Log.license.error("License validation error")
            }
        } catch {
            Log.license.error("Failed to check license status: \(error.localizedDescription)")
        }
    }

private func parseExpirationDate(_ dateString: String) -> Date? {
    // 1. Try ISO8601 with fractional seconds
    if let date = Self.iso8601WithFractional.date(from: dateString) {
        return date
    }
    
    // 2. Try ISO8601 standard
    if let date = Self.iso8601Standard.date(from: dateString) {
        return date
    }
    
    // 3. Try manual formatter for slight variations (Python Default)
    if let date = Self.pythonDefaultFormatter.date(from: dateString) {
        return date
    }
    
    // 3.1 Try 3 digits fractional
    if let date = Self.threeDigitFractionalFormatter.date(from: dateString) {
        return date
    }

    // 4. Try simple SQL format
    if let date = Self.simpleSQLFormatter.date(from: dateString) {
        return date
    }
    
    // 5. Fallback: Try removing fractional part if nothing else works
    let truncated = dateString.components(separatedBy: ".").first ?? dateString
    return Self.truncatedISOFormatter.date(from: truncated)
}
    
    /// Removes the license key (log out / reset).
    func removeKey() {
        self.licenseKey = nil
        self.isPro = false
        self.expirationDate = nil
        self.removeExpirationDate()
        self.cancelNotifications()
        
        deleteFromKeychain()
        removeFromCloud()
    }
    
    // MARK: - Internal Logic
    
    private func saveExpirationDate(_ date: Date?) {
        UserDefaults.standard.set(date, forKey: expirationDateKey)
    }
    
    private func loadExpirationDate() {
        self.expirationDate = UserDefaults.standard.object(forKey: expirationDateKey) as? Date
    }
    
    private func removeExpirationDate() {
        UserDefaults.standard.removeObject(forKey: expirationDateKey)
    }
    
    // MARK: - iCloud Sync
    
    @objc private func iCloudStoreDidChange(notification: Notification) {
        checkForCloudKey()
    }
    
    private func checkForCloudKey() {
        guard isCloudAvailable else { return }
        
        if let cloudKey = NSUbiquitousKeyValueStore.default.string(forKey: iCloudKey),
           !cloudKey.isEmpty,
           cloudKey != self.licenseKey {
            // Found a new/different key in cloud, adopt it
            Log.license.info("Found key in iCloud")
            Task {
                do {
                    _ = try await self.activate(key: cloudKey)
                } catch {
                    Log.license.error("Failed to activate cloud key: \(error.localizedDescription)")
                }
            }
        }
    }
    
    private func saveToCloud(key: String) {
        guard isCloudAvailable else { return }
        
        NSUbiquitousKeyValueStore.default.set(key, forKey: iCloudKey)
        NSUbiquitousKeyValueStore.default.synchronize()
    }
    
    private func removeFromCloud() {
        guard isCloudAvailable else { return }
        NSUbiquitousKeyValueStore.default.removeObject(forKey: iCloudKey)
        NSUbiquitousKeyValueStore.default.synchronize()
    }
    
    // MARK: - Keychain
    
    private func saveToKeychain(key: String) {
        let data = Data(key.utf8)
        
        // Create query
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: keychainAccount,
            kSecValueData as String: data
        ]
        
        // Delete existing item first to ensure update
        SecItemDelete(query as CFDictionary)
        
        // Add new item
        let status = SecItemAdd(query as CFDictionary, nil)
        if status != errSecSuccess {
            Log.license.error("Error saving to Keychain: \(status)")
        }
    }
    
    private func loadFromKeychain() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        
        var dataTypeRef: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &dataTypeRef)
        
        if status == errSecSuccess, let data = dataTypeRef as? Data, let key = String(data: data, encoding: .utf8) {
            self.licenseKey = key
            self.isPro = true
        } else {
            self.licenseKey = nil
            self.isPro = false
        }
    }
    
    private func deleteFromKeychain() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
    }
}
