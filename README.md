# Rune

**Rune** is a native iOS reader application specializing in foreign language literature. Its primary differentiator is **contextual AI translation**, which analyzes author style, plot context, and surrounding text to provide artistic, seamless translations that preserve the reading experience.

## ✨ Key Features

### 🧠 Contextual AI Translation
Unlike standard translators, Rune analyzes the text's context (up to 5 previous paragraphs) to ensure accurate and stylistically appropriate translations.
-   **Style Preservation:** Maintains the author's voice.
-   **Incremental Updates:** Translations replace original text smoothly without layout shifts.
-   **Offline Caching:** All translations are cached locally using SwiftData.

### 📚 Smart Library & Parsing
-   **Supported Formats:** `.fb2`, `.epub`, `.txt`.
-   **Deep Parsing:** Custom parsers (`FB2Parser`, `EPUBParser`) structure books into unique, addressable paragraphs.
-   **Stability:** Paragraph IDs are content-hashed, ensuring translations persist even if the file is re-imported.

### 📖 Custom Read Engine
Built on **CoreText** and **TextKit 2** instead of standard WebViews for maximum performance and control.
-   **Two Modes:**
    -   **Paged:** Mathematically calculated page breaks tailored to the screen.
    -   **Scroll:** Infinite scrolling with smart content loading.
-   **Instant Layout:** Font, size, and styling changes apply instantly in the background.

### 🎨 Premium UX/UI
-   **Design:** Minimalist, Apple Books-inspired aesthetic.
-   **Themes:** Multiple reading themes (White, Paper, Sepia, Nord, OLED Dark) that adapt contrast and accents.
-   **Haptics:** Tactile feedback for page turns and UI interactions using `HapticsHelper`.

## 🛠 Tech Stack

-   **Platform:** iOS 16+
-   **Language:** Swift 5.9+ (Swift 6 Concurrency)
-   **UI:** SwiftUI + UIKit (for complex text rendering)
-   **Data:** SwiftData (Modern persistence)
-   **Architecture:** MVVM + Services + Actors
-   **Concurrency:** extensive use of `async/await` and `Actors` for non-blocking UI.

## 🚀 Getting Started

1.  **Clone the repository:**
    ```bash
    git clone <repository-url>
    ```
2.  **Open the project:**
    Open `AiReader.xcodeproj` in Xcode 15 or later.
3.  **Run the app:**
    Select an iOS Simulator or Device and press `Cmd + R`.

## 📂 Project Structure

-   `AiReaderApp.swift`: App entry point and SwiftData container setup.
-   `Views/`: SwiftUI views (Library, Reader, Settings).
-   `Services/`: Core logic (Parsers, TranslationManager, Network).
-   `Models/`: SwiftData models (`SDBook`, `Translation`).
-   `Utils/`: Helper extensions and utilities.

## 🔐 Licensing

Rune uses a custom **Key-based Authentication** system stored securely in keychain and synced via iCloud.
-   **Free Mode:** Full reader functionality.
-   **Pro Mode (Activated):** Unlock AI translation features.

---
*Created with ❤️ for language learners.*
