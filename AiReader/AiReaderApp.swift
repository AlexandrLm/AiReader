//
//  AiReaderApp.swift
//  AiReader
//
//  Created by Aleksandr on 1/2/26.
//

import SwiftUI

@main
struct AiReaderApp: App {
    @StateObject private var bookManager = BookManager()

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environmentObject(bookManager)
        }
    }
}
