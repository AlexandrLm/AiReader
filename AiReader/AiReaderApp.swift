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
            SDSavedQuote.self,
            SDReadingEvent.self,
            SDAnnotation.self
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: modelConfiguration)
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()
    
    @StateObject private var bookManager = BookManager(modelContainer: sharedModelContainer)
    @StateObject private var subscriptionManager = RevenueCatSubscriptionManager.shared
    @StateObject private var energyManager = TranslationEnergyManager.shared
    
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
                .environmentObject(bookManager)
                .environmentObject(subscriptionManager)
                .environmentObject(energyManager)
                .modelContainer(Self.sharedModelContainer)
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
