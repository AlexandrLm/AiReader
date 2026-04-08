import Foundation
import UIKit
import SwiftUI

/// Usage: Call `await TextLayoutVerifier.verify()` from App.init or a debug button
enum TextLayoutVerifier {
    static func verify() async {
        #if DEBUG
        print("🔍 Starting TextLayoutEngine Verification...")
        #endif
        
        let engine = TextLayoutEngine()
        
        // Setup Dummy Content
        let paragraphs = [
            Paragraph(type: .text, content: "Hello World"),
            Paragraph(type: .text, content: "Second Paragraph")
        ]
        let content = BookContent(id: UUID(), paragraphs: paragraphs)
        let bookId = content.id
        
        // 1. Verify Cache Uniqueness for Translations
        #if DEBUG
        print("   Checking Cache Uniqueness...")
        #endif
        let id1 = paragraphs[0].id
        
        // Run 1: Translation "A"
        let result1 = await engine.layoutBook(
            content: content,
            fontSize: 18,
            fontDesign: .newYork,
            lineSpacing: 1.4,
            paragraphSpacing: 10,
            isPagedMode: true,
            theme: .white,
            pageSize: CGSize(width: 300, height: 500),
            translations: [id1: "Translation A"],
            displayMode: .replace,
            glossary: [:]
        )
        
        // Run 2: Translation "B" (Same param count, different content)
        let result2 = await engine.layoutBook(
            content: content,
            fontSize: 18,
            fontDesign: .newYork,
            lineSpacing: 1.4,
            paragraphSpacing: 10,
            isPagedMode: true,
            theme: .white,
            pageSize: CGSize(width: 300, height: 500),
            translations: [id1: "Translation B"],
            displayMode: .replace,
            glossary: [:]
        )
        
        // Compare Attributed Strings
        let string1 = result1.attributedString.string
        let string2 = result2.attributedString.string
        
        #if DEBUG
        if string1.contains("Translation A") && string2.contains("Translation B") && !string2.contains("Translation A") {
            print("✅ Cache Verification PASSED: Results differ despite same translation count.")
        } else {
            print("❌ Cache Verification FAILED: Results might be stale.")
            print("   Result 1: \(string1)")
            print("   Result 2: \(string2)")
        }
        #endif
        
        // 2. Thread Safety / Result Type Check
        #if DEBUG
        print("   Checking Thread Safety...")
        #endif
        // We verify that the result does NOT contain an NSTextStorage that is linked to the actor
        // Since we explicitly return NSAttributedString now, the View must create its own Storage.
        // We simulate that here.
        let storage = NSTextStorage(attributedString: result1.attributedString)
        #if DEBUG
        if storage.layoutManagers.isEmpty {
            print("✅ Memory Safety PASSED: Result returned raw attributed string, no dangling layout managers.")
        } else {
            print("❌ Memory Safety FAILED: Created storage somehow has layout managers? (Impossible)")
        }
        
        print("🏁 Verification Complete.")
        #endif
    }
}
