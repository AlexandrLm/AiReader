import Foundation
import Security
import Combine

/// Service responsible for managing the Pro access license key.
/// Handles storage in Keychain (secure local) and iCloud (sync).
@MainActor
class LicenseService: ObservableObject {
    static let shared = LicenseService()
    
    @Published private(set) var licenseKey: String?
    @Published private(set) var isPro: Bool = false
    
    private let keychainAccount = "AiReaderLicenseKey"
    private let iCloudKey = "AiReaderLicenseKey_iCloud"
    
    private init() {
        // Load initially from Keychain, then check iCloud
        self.loadFromKeychain()
        
        // Listen for iCloud changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(iCloudStoreDidChange),
            name: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: NSUbiquitousKeyValueStore.default
        )
        
        // Sync on startup
        NSUbiquitousKeyValueStore.default.synchronize()
        self.checkForCloudKey()
    }
    
    // MARK: - Public API
    
    /// Activates the app with a given key.
    /// - Parameter key: The license key string.
    /// - Returns: Boolean indicating if the format was valid (mock validation for now).
    func activate(key: String) -> Bool {
        let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Basic format validation (MVP: just check not empty and maybe length/prefix)
        guard !trimmedKey.isEmpty else { return false }
        // Example validation: You might expect "KEY-..." format
        // guard trimmedKey.hasPrefix("KEY-") else { return false } // Uncomment if strict
        
        self.licenseKey = trimmedKey
        self.isPro = true
        
        saveToKeychain(key: trimmedKey)
        saveToCloud(key: trimmedKey)
        
        return true
    }
    
    /// Removes the license key (log out / reset).
    func removeKey() {
        self.licenseKey = nil
        self.isPro = false
        
        deleteFromKeychain()
        removeFromCloud()
    }
    
    // MARK: - Internal Logic
    
    private func validateKey(_ key: String) -> Bool {
        // TODO: Add robust validation logic (e.g. format check)
        return !key.isEmpty
    }
    
    // MARK: - iCloud Sync
    
    @objc private func iCloudStoreDidChange(notification: Notification) {
        checkForCloudKey()
    }
    
    private func checkForCloudKey() {
        if let cloudKey = NSUbiquitousKeyValueStore.default.string(forKey: iCloudKey),
           !cloudKey.isEmpty,
           cloudKey != self.licenseKey {
            // Found a new/different key in cloud, adopt it
            print("LicenseService: Found key in iCloud: \(cloudKey)")
            _ = self.activate(key: cloudKey)
        }
    }
    
    private func saveToCloud(key: String) {
        NSUbiquitousKeyValueStore.default.set(key, forKey: iCloudKey)
        NSUbiquitousKeyValueStore.default.synchronize()
    }
    
    private func removeFromCloud() {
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
            print("LicenseService: Error saving to Keychain: \(status)")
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
