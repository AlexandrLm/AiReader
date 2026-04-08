import SwiftUI
import SwiftData
import RevenueCat

@main
struct AiReaderApp: App {
    // Static shared container to avoid self-capture issues in WindowGroup
    static let sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Translation.self,
            SDBook.self,
            SDChapter.self,
            GlossaryItem.self,
            SDAnnotation.self
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        
        // 1. Try to create container
        if let container = try? ModelContainer(for: schema, configurations: modelConfiguration) {
            return container
        }
        
        print("[AiReader] ModelContainer creation failed, attempting recovery...")
        
        // 2. Delete all SQLite files using exact URL from configuration
        deleteSwiftDataStore(at: modelConfiguration.url)
        
        // 3. Try again
        if let container = try? ModelContainer(for: schema, configurations: modelConfiguration) {
            print("[AiReader] ModelContainer recovered successfully")
            return container
        }
        
        // 4. Last resort — In-Memory
        let fallbackConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        if let container = try? ModelContainer(for: schema, configurations: fallbackConfig) {
            print("[AiReader] WARNING: Running in-memory only mode due to persistent storage failure")
            return container
        }
        
        fatalError("Could not create ModelContainer even after recovery attempts")
    }()
    
    private static func deleteSwiftDataStore(at url: URL) {
        let fileManager = FileManager.default
        let basePath = url.path
        
        // SQLite creates 3 related files. Delete all together.
        let filesToDelete = [
            basePath,
            basePath + "-shm",
            basePath + "-wal"
        ]
        
        for file in filesToDelete {
            if fileManager.fileExists(atPath: file) {
                do {
                    try fileManager.removeItem(atPath: file)
                    print("[AiReader] Deleted corrupted store file: \(file)")
                } catch {
                    print("[AiReader] Could not delete store file \(file): \(error.localizedDescription)")
                }
            }
        }
    }
    
    @State private var bookManager = BookManager(modelContainer: sharedModelContainer)
    @State private var subscriptionManager = RevenueCatSubscriptionManager.shared
    @State private var energyManager = TranslationEnergyManager.shared
    @State private var globalToast: ToastItem? = nil
    
    init() {
        
        // Configure RevenueCat SDK
        RevenueCatSubscriptionManager.shared.configure()
        
        // Configure Yandex Mobile Ads SDK for rewarded ads
        RewardedAdManager.shared.configure()
    }

    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environment(bookManager)
                .environment(subscriptionManager)
                .environment(energyManager)
                .modelContainer(Self.sharedModelContainer)
                // Handle files shared from other apps (Telegram, Files, Safari, etc.)
                .onOpenURL { url in
                    handleIncomingURL(url)
                }
                .toast($globalToast)
        }
    }
    
    // MARK: - External Import
    
    private func handleIncomingURL(_ url: URL) {
        Task { @MainActor in
            bookManager.isImportingExternal = true
            let importedBooks = await bookManager.importFileOrArchive(from: url)
            bookManager.isImportingExternal = false
            
            let generator = UINotificationFeedbackGenerator()
            if !importedBooks.isEmpty {
                generator.notificationOccurred(.success)
                let message = importedBooks.count == 1 
                    ? "Книга успешно добавлена!" 
                    : "Успешно добавлено книг: \(importedBooks.count)"
                globalToast = ToastItem(message: message, type: .success)
            } else {
                generator.notificationOccurred(.error)
                globalToast = ToastItem(message: "Не удалось импортировать книгу", type: .error)
            }
            
            // Clean up the Inbox copy — BookImportService already copied the file
            // to StorageService.booksDirectory, so the Inbox original is no longer needed.
            cleanUpInbox(url: url)
        }
    }
    
    private func cleanUpInbox(url: URL) {
        guard url.path.contains("/Documents/Inbox/") else { return }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            // Non-fatal: file may have already been removed or was opened in-place
            print("[AiReader] Could not clean up Inbox file: \(error.localizedDescription)")
        }
    }
}

class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    
    // Show notifications even when app is in foreground
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .badge])
    }
}
