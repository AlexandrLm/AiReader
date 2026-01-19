import Foundation
import os.log

/// Centralized logging utility using OSLog for better performance and privacy.
enum Log {
    // MARK: - Subsystem & Categories
    
    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.aireader"
    
    nonisolated(unsafe) static let general = Logger(subsystem: subsystem, category: "General")
    nonisolated(unsafe) static let translation = Logger(subsystem: subsystem, category: "Translation")
    nonisolated(unsafe) static let database = Logger(subsystem: subsystem, category: "Database")
    nonisolated(unsafe) static let parsing = Logger(subsystem: subsystem, category: "Parsing")
    nonisolated(unsafe) static let layout = Logger(subsystem: subsystem, category: "Layout")
    nonisolated(unsafe) static let license = Logger(subsystem: subsystem, category: "License")
    nonisolated(unsafe) static let network = Logger(subsystem: subsystem, category: "Network")
    
    // MARK: - Convenience Methods
    
    static func debug(_ message: String, category: Logger = general) {
        category.debug("\(message, privacy: .public)")
    }
    
    static func info(_ message: String, category: Logger = general) {
        category.info("\(message, privacy: .public)")
    }
    
    static func error(_ message: String, category: Logger = general) {
        category.error("\(message, privacy: .public)")
    }
    
    static func fault(_ message: String, category: Logger = general) {
        category.fault("\(message, privacy: .public)")
    }
}
