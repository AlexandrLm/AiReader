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
    @StateObject private var bookManager = BookManager()
    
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
                .modelContainer(for: Translation.self)
        }
    }
}
