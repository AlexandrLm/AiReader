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

        do {
            return try ModelContainer(for: schema, configurations: modelConfiguration)
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()
    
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
