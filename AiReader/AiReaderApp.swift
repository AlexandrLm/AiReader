//
//  AiReaderApp.swift
//  AiReader
//
//  Created by Aleksandr on 1/2/26.
//

import SwiftUI
import SwiftData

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
    
    init() {
        // Fix for CoreData "Application Support" missing error
        let fileManager = FileManager.default
        if let supportDir = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
             if !fileManager.fileExists(atPath: supportDir.path) {
                 try? fileManager.createDirectory(at: supportDir, withIntermediateDirectories: true)
             }
        }
    }

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environmentObject(bookManager)
                .modelContainer(Self.sharedModelContainer)
        }
    }
}
