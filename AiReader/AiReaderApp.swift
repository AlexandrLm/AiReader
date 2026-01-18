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
            SDParagraph.self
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
    
    init() {
        // Fix for CoreData "Application Support" missing error
        let fileManager = FileManager.default
        if let supportDir = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
             if !fileManager.fileExists(atPath: supportDir.path) {
                 try? fileManager.createDirectory(at: supportDir, withIntermediateDirectories: true)
             }
        }
        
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
