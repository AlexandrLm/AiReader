<div align="center">

<img src="docs/icon.png" alt="Rune" width="112">

<h1>Rune</h1>

### Read books in the original. Understand every line.

An iOS reader for foreign-language books. Its AI translation reads the
surrounding text and keeps the author's style, and pages are drawn by a custom
CoreText / TextKit 2 engine.

![iOS 26.2+](https://img.shields.io/badge/iOS-26.2%2B-000000?style=flat-square&logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-5-F05138?style=flat-square&logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI%20%2B%20UIKit-0A84FF?style=flat-square)
![SwiftData](https://img.shields.io/badge/storage-SwiftData-FFFFFF?style=flat-square&labelColor=000000)
![TextKit 2](https://img.shields.io/badge/layout-CoreText%20%C2%B7%20TextKit%202-FFFFFF?style=flat-square&labelColor=000000)

[Features](#features) ·
[Translation](#how-translation-works) ·
[Reading engine](#reading-engine) ·
[Getting started](#getting-started) ·
[Architecture](#architecture)

</div>

---

## Why

An ordinary translator sees one sentence at a time. It doesn't know who is
speaking, what happened a page ago, or that the book's hero is called *Bow*.
Rune sends the paragraphs that come before the passage, along with the book's
own glossary. The result reads like a literary translation that fits into the
page, not like machine output dropped on top.

## Features

<table>
<tr>
<td width="50%" valign="top">

**Contextual AI translation**<br>
Each batch of paragraphs is translated together with the 5 paragraphs before
it and the book's glossary. The translation streams into the page without
shifting your reading position.

</td>
<td width="50%" valign="top">

**Original, translation or both**<br>
Switch between the original only, the translation in its place, or both side
by side. Every translated paragraph is cached on the device.

</td>
</tr>
<tr>
<td valign="top">

**A glossary for every book**<br>
Pin how names and terms are translated. The glossary goes with every
request, so *Bow* stays a name and never turns into a "bow".

</td>
<td valign="top">

**Highlights and notes**<br>
Highlight in five colors, add notes, and export everything to Markdown or a
typeset PDF. Turn any passage into a shareable quote card.

</td>
</tr>
<tr>
<td valign="top">

**FB2, EPUB and TXT**<br>
Custom parsers split a book into paragraphs with stable IDs, which are hashed
from the content. Translations and highlights survive a re-import.

</td>
<td valign="top">

**A library that stays tidy**<br>
Folders, filters, covers, editing book details, chapter navigation,
footnotes, and full-text search inside a book.

</td>
</tr>
<tr>
<td valign="top">

**Seven reading themes**<br>
White, Paper, Sepia, Solarized, Nord, Dark and OLED Black. Each theme tunes
contrast and accent colors, not just the background.

</td>
<td valign="top">

**Feels physical**<br>
Paged or scrolling reading, skeleton loaders while a book is typeset, and
haptic feedback on page turns.

</td>
</tr>
</table>

## How translation works

```mermaid
sequenceDiagram
    participant R as Reader
    participant TM as TranslationManager
    participant S as Translation proxy
    participant DB as SwiftData

    R->>TM: you're on paragraph n
    TM->>DB: cached translations?
    DB-->>TM: hits
    TM->>S: batch (≤ 2500 chars) + 5 previous paragraphs + glossary + book info
    S-->>TM: translated segments
    TM->>DB: save
    TM-->>R: replace paragraphs, keep position
```

- **Translation runs ahead of you.** It starts from your actual position and
  prefetches the paragraphs that come next. Requests are debounced, and
  duplicate batches are skipped.
- **Batch size adapts to the text.** A batch holds 1 to 20 paragraphs and at
  most 2,500 characters. A failed batch is retried up to 3 times.
- **The model runs on a server.** Rune talks to a separate proxy service,
  which is not part of this repository.

## Reading engine

Rune draws pages itself instead of using a web view:

- `TextLayoutEngine` lays out the text in the background with CoreText and
  TextKit 2. A change of font, size or spacing applies at once, without
  reopening the book.
- **Paged mode** cuts pages exactly to the screen size. **Scroll mode** is an
  endless feed that loads content as you go.
- When a translation is longer or shorter than the original, only that
  paragraph is measured again, so your place in the book doesn't jump.

## Pro and free reading

The reader itself is free. AI translation uses an energy system:

- **Free users** spend energy as they translate. Energy refills over time,
  and watching a rewarded video ad tops it up.
- **Pro subscribers** translate without limits. Subscriptions are handled by
  RevenueCat.

## Getting started

**You need** Xcode 26 or later with the iOS 26.2 SDK.

```bash
git clone https://github.com/AlexandrLm/AiReader.git
open AiReader/AiReader.xcodeproj
```

1. Xcode resolves the Swift packages on its own: RevenueCat, Yandex Mobile
   Ads and swift-markdown.
2. Pick a simulator or a device and run the app with **⌘R**.
3. Import an `.fb2`, `.epub` or `.txt` file from the library.

> [!NOTE]
> The translation server address is set in
> [`AppConfiguration.API.baseURL`](AiReader/Utils/AppConfiguration.swift).
> Point it at your own instance of the translation proxy.

## Architecture

The app uses MVVM with services and actors. SwiftData stores the books,
folders, translations, highlights and glossary entries.

```mermaid
flowchart LR
    V["SwiftUI views<br/>Library · Reader · Settings"] --> VM["ViewModels<br/>Library · Reader · Pagination"]
    VM --> TL["TextLayoutEngine<br/>CoreText + TextKit 2"]
    VM --> TM["TranslationManager"]
    TM --> TS["TranslationService"] --> P[("Translation proxy")]
    VM --> BI["BookImportService<br/>FB2 · EPUB · TXT parsers"]
    VM --> AN["AnnotationService<br/>+ export"]
    TM --> DB[("SwiftData")]
    BI --> DB
    AN --> DB
```

### Project layout

| Path | What's inside |
| :-- | :-- |
| `AiReader/AiReaderApp.swift` | Entry point and the SwiftData container |
| `AiReader/Models` | Books, paragraphs, translations, highlights, glossary, rendered pages |
| `AiReader/ViewModels` | Library, reader and pagination controllers |
| `AiReader/Views` | Library, reader, overlays, search, highlights, glossary, quote cards, settings |
| `AiReader/Services` | Parsers, layout engine, translation, import, highlights and export, subscriptions, ads |
| `AiReader/Utils` | Configuration, design system, haptics, logging, ZIP |

<div align="center">
<br>
<sub>Made for people who read in more than one language.</sub>
</div>
