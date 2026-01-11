import UIKit
import SwiftUI

extension NSAttributedString.Key {
    nonisolated(unsafe) static let paragraphId = NSAttributedString.Key("AiReader.ParagraphId")
    nonisolated(unsafe) static let isTranslated = NSAttributedString.Key("AiReader.IsTranslated")
}

enum ParagraphUpdateAction {
    case translate(String)
    case revert
}

actor TextLayoutEngine {
    struct LayoutResult {
        let textStorage: NSTextStorage
        let pages: [RenderPage]
        let paragraphRanges: [NSRange]
        let paragraphIndexMap: [UUID: Int]
    }
    
    struct LayoutResultV2 {
        let textStorage: NSTextStorage
        let paragraphRanges: [NSRange]
        let paragraphIndexMap: [UUID: Int]
    }
    
    struct LayoutCacheKey: Hashable {
        let settingsHash: Int
        let themeRaw: String
        let pageSize: CGSize
        let paragraphCount: Int
        let translationsCount: Int
        
        init(settings: ReaderSettings, theme: ReaderTheme, pageSize: CGSize, content: BookContent, translations: [UUID: String]) {
            var hasher = Hasher()
            hasher.combine(settings.fontSize)
            hasher.combine(settings.fontDesign)
            hasher.combine(settings.lineSpacing)
            hasher.combine(settings.paragraphSpacing)
            hasher.combine(settings.isPagedMode)
            self.settingsHash = hasher.finalize()
            
            self.themeRaw = theme.rawValue
            self.pageSize = pageSize
            self.paragraphCount = content.paragraphs.count
            self.translationsCount = translations.count
        }
    }
    
    private var layoutCache: [LayoutCacheKey: LayoutResult] = [:]
    private var layoutCacheV2: [Int: LayoutResultV2] = [:] 
    private let maxCacheSize = 3
    
    func clearCache() {
        layoutCache.removeAll()
        layoutCacheV2.removeAll()
    }
    
    func layoutBook(
        content: BookContent,
        settings: ReaderSettings,
        theme: ReaderTheme,
        pageSize: CGSize,
        safeAreaInsets: UIEdgeInsets = .zero,
        translations: [UUID: String] = [:]
    ) -> LayoutResult {
        
        let cacheKey = LayoutCacheKey(
            settings: settings,
            theme: theme,
            pageSize: pageSize,
            content: content,
            translations: translations
        )
        
        if let cached = layoutCache[cacheKey] {
            print("📦 TextLayoutEngine: Using cached layout (\(cached.pages.count) pages)")
            return cached
        }
        
        print("⚙️ TextLayoutEngine: Computing layout for \(content.paragraphs.count) paragraphs...")
        let startTime = CFAbsoluteTimeGetCurrent()
        
        let (fullText, paragraphIndexMap, paragraphRanges) = constructAttributedText(from: content, settings: settings, theme: theme, translations: translations)
        let textStorage = NSTextStorage(attributedString: fullText)
        
        let layoutManager = NSLayoutManager()
        layoutManager.allowsNonContiguousLayout = false
        textStorage.addLayoutManager(layoutManager)
        
        let horizontalPadding: CGFloat = 20
        let verticalPadding: CGFloat = 20
        
        let contentWidth = max(pageSize.width - safeAreaInsets.left - safeAreaInsets.right - (horizontalPadding * 2), 100)
        let contentHeight = max(pageSize.height - safeAreaInsets.top - safeAreaInsets.bottom - (verticalPadding * 2), 100)
        
        let contentSize = CGSize(width: contentWidth, height: contentHeight)
        let contentInsets = UIEdgeInsets(
            top: safeAreaInsets.top + verticalPadding,
            left: safeAreaInsets.left + horizontalPadding,
            bottom: safeAreaInsets.bottom + verticalPadding,
            right: safeAreaInsets.right + horizontalPadding
        )
        
        // 1. Measure total layout to ensure glyph generation
        let measureContainer = NSTextContainer(size: CGSize(width: contentWidth, height: .greatestFiniteMagnitude))
        measureContainer.lineFragmentPadding = 0
        measureContainer.lineBreakMode = .byWordWrapping
        layoutManager.addTextContainer(measureContainer)
        
        layoutManager.ensureLayout(for: measureContainer)
        let totalGlyphRange = layoutManager.glyphRange(for: measureContainer)
        
        layoutManager.removeTextContainer(at: 0)
        
        // 2. Paginate using the laid out glyphs
        var pages: [RenderPage] = []
        var pageIndex = 0
        var currentGlyphLocation = totalGlyphRange.location
        let endGlyphLocation = NSMaxRange(totalGlyphRange)
        
        while currentGlyphLocation < endGlyphLocation {
            let textContainer = NSTextContainer(size: contentSize)
            textContainer.lineFragmentPadding = 0
            textContainer.maximumNumberOfLines = 0
            textContainer.lineBreakMode = .byWordWrapping
            
            layoutManager.addTextContainer(textContainer)
            layoutManager.ensureLayout(for: textContainer)
            
            let pageGlyphRange = layoutManager.glyphRange(for: textContainer)
            
            if pageGlyphRange.length == 0 {
                break
            }
            
            let charRange = layoutManager.characterRange(forGlyphRange: pageGlyphRange, actualGlyphRange: nil)
            
            var startId: UUID? = nil
            var endId: UUID? = nil
            
            let storageLength = textStorage.length
            if charRange.location < storageLength {
                startId = textStorage.attribute(.paragraphId, at: charRange.location, effectiveRange: nil) as? UUID
            }
            
            let endCharIndex = min(max(charRange.upperBound - 1, charRange.location), storageLength - 1)
            if endCharIndex >= 0 && endCharIndex < storageLength {
                endId = textStorage.attribute(.paragraphId, at: endCharIndex, effectiveRange: nil) as? UUID
            }
            
            let startIdx = startId.flatMap { paragraphIndexMap[$0] } ?? 0
            let endIdx = endId.flatMap { paragraphIndexMap[$0] } ?? 0
            
            pages.append(RenderPage(
                id: pageIndex,
                range: charRange,
                textStorage: textStorage,
                contentInsets: contentInsets,
                startParagraphIndex: startIdx,
                endParagraphIndex: endIdx
            ))
            
            currentGlyphLocation = NSMaxRange(pageGlyphRange)
            pageIndex += 1
        }
        
        let result = LayoutResult(
            textStorage: textStorage, 
            pages: pages,
            paragraphRanges: paragraphRanges,
            paragraphIndexMap: paragraphIndexMap
        )
        
        layoutCache[cacheKey] = result
        
        if layoutCache.count > maxCacheSize {
            layoutCache.removeValue(forKey: layoutCache.keys.first!)
        }
        
        let elapsed = CFAbsoluteTimeGetCurrent() - startTime
        print("✅ TextLayoutEngine: Layout complete - \(pages.count) pages in \(String(format: "%.2f", elapsed))s")
        
        return result
    }
    
    func layoutBookV2(
        content: BookContent,
        settings: ReaderSettings,
        theme: ReaderTheme,
        translations: [UUID: String] = [:] 
    ) -> LayoutResultV2 {
        let result = NSMutableAttributedString()
        var indexMap: [UUID: Int] = [:]
        var paragraphRanges: [NSRange] = []
        
        for (index, paragraph) in content.paragraphs.enumerated() {
            indexMap[paragraph.id] = index
            let startLocation = result.length
            
            let paraString = createStyledParagraph(
                paragraph: paragraph,
                translation: translations[paragraph.id],
                settings: settings,
                theme: theme
            )
            
            result.append(paraString)
            paragraphRanges.append(NSRange(location: startLocation, length: paraString.length))
            
            let attributes = paraString.length > 0 ? paraString.attributes(at: 0, effectiveRange: nil) : [:]
            let separator = NSAttributedString(string: "\n", attributes: attributes)
            result.append(separator)
        }
        
        let textStorage = NSTextStorage(attributedString: result)
        
        return LayoutResultV2(
            textStorage: textStorage,
            paragraphRanges: paragraphRanges,
            paragraphIndexMap: indexMap
        )
    }
    
    /// Updates specific paragraphs without rebuilding the entire storage.
    @MainActor
    func updateParagraphs(
        in textStorage: NSTextStorage,
        updates: [(index: Int, paragraph: Paragraph, action: ParagraphUpdateAction)],
        currentRanges: [NSRange],
        settings: ReaderSettings,
        theme: ReaderTheme
    ) -> [NSRange] {
        var mutableRanges = currentRanges
        
        // Use descending order to avoid shifting issues when processing multiple updates
        let sortedUpdates = updates.sorted { $0.index > $1.index }
        
        textStorage.beginEditing()
        
        for update in sortedUpdates {
            let index = update.index
            guard index < mutableRanges.count else { continue }
            
            let currentRange = mutableRanges[index]
            
            if NSMaxRange(currentRange) > textStorage.length {
                print("TextLayoutEngine: Range out of bounds for paragraph \(index)")
                continue
            }
            
            let translationText: String?
            if case .translate(let text) = update.action {
                translationText = text
            } else {
                translationText = nil
            }
            
            let newAttrString = createStyledParagraph(
                paragraph: update.paragraph,
                translation: translationText,
                settings: settings,
                theme: theme
            )
            
            let originalLength = currentRange.length
            let newLength = newAttrString.length
            let delta = newLength - originalLength
            
            textStorage.replaceCharacters(in: currentRange, with: newAttrString)
            mutableRanges[index] = NSRange(location: currentRange.location, length: newLength)
            
            if delta != 0 {
                for i in (index + 1)..<mutableRanges.count {
                    mutableRanges[i].location += delta
                }
            }
        }
        
        textStorage.endEditing()
        return mutableRanges
    }
    
    private func constructAttributedText(from content: BookContent, settings: ReaderSettings, theme: ReaderTheme, translations: [UUID: String]) -> (NSAttributedString, [UUID: Int], [NSRange]) {
        let result = NSMutableAttributedString()
        var indexMap: [UUID: Int] = [:]
        var paragraphRanges: [NSRange] = []
        
        for (index, paragraph) in content.paragraphs.enumerated() {
            indexMap[paragraph.id] = index
            let startLocation = result.length
            
            let paraString = createStyledParagraph(
                paragraph: paragraph,
                translation: translations[paragraph.id],
                settings: settings,
                theme: theme
            )
            
            result.append(paraString)
            paragraphRanges.append(NSRange(location: startLocation, length: paraString.length))
            
            let attributes = paraString.length > 0 ? paraString.attributes(at: 0, effectiveRange: nil) : [:]
            let separator = NSAttributedString(string: "\n", attributes: attributes)
            result.append(separator)
        }
        
        return (result, indexMap, paragraphRanges)
    }
    
    nonisolated func createStyledParagraph(
        paragraph: Paragraph,
        translation: String?,
        settings: ReaderSettings,
        theme: ReaderTheme
    ) -> NSMutableAttributedString {
        let isTranslated = translation != nil
        let displayText = translation ?? paragraph.content
        var paraString: NSMutableAttributedString
        
        switch paragraph.type {
        case .header:
            paraString = makeHeaderAttrString(displayText, settings: settings, theme: theme, isTranslated: isTranslated)
        case .subtitle:
            paraString = makeSubtitleAttrString(displayText, settings: settings, theme: theme, isTranslated: isTranslated)
        case .text:
            paraString = makeBodyAttrString(displayText, settings: settings, theme: theme, isTranslated: isTranslated)
        }
        
        let fullRange = NSRange(location: 0, length: paraString.length)
        paraString.addAttribute(.paragraphId, value: paragraph.id, range: fullRange)
        
        // Mark as translated for potential animation or visual feedback
        if isTranslated {
            paraString.addAttribute(.isTranslated, value: true, range: fullRange)
        }
        
        return paraString
    }
    
    private final class FontCache: @unchecked Sendable {
        private let cache = NSCache<NSString, UIFont>()
        
        init() {
            cache.countLimit = 50 
        }
        
        func get(_ key: String) -> UIFont? {
            cache.object(forKey: key as NSString)
        }
        
        func set(_ key: String, font: UIFont) {
            cache.setObject(font, forKey: key as NSString)
        }
    }
    
    private static let fontCache = FontCache()
    
    private nonisolated func getFont(settings: ReaderSettings, size: CGFloat, bold: Bool = false) -> UIFont {
        let designName: String
        switch settings.fontDesign.design {
        case .serif: designName = "serif"
        case .rounded: designName = "rounded"
        case .monospaced: designName = "mono"
        default: designName = "default"
        }
        let cacheKey = "\(Int(size * 10))-\(designName)-\(bold)" 
        
        if let cachedFont = Self.fontCache.get(cacheKey) {
            return cachedFont
        }
        
        let systemDesign: UIFontDescriptor.SystemDesign
        switch settings.fontDesign.design {
        case .serif: systemDesign = .serif
        case .rounded: systemDesign = .rounded
        case .monospaced: systemDesign = .monospaced
        default: systemDesign = .default
        }
        
        var descriptor = UIFont.systemFont(ofSize: size).fontDescriptor.withDesign(systemDesign) ?? UIFont.systemFont(ofSize: size).fontDescriptor
        
        if bold {
            descriptor = descriptor.withSymbolicTraits(.traitBold) ?? descriptor
        }
        
        let font = UIFont(descriptor: descriptor, size: size)
        Self.fontCache.set(cacheKey, font: font)
        
        return font
    }
    
    private nonisolated func makeHeaderAttrString(_ text: String, settings: ReaderSettings, theme: ReaderTheme, isTranslated: Bool = false) -> NSMutableAttributedString {
        let font = getFont(settings: settings, size: settings.fontSize * 1.5, bold: true)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        paragraphStyle.paragraphSpacing = settings.paragraphSpacing
        paragraphStyle.lineHeightMultiple = 1.2
        
        let textColor = isTranslated 
            ? UIColor(theme.tintColor).withAlphaComponent(0.9)
            : UIColor(theme.textColor)
        
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle
        ]
        
        return NSMutableAttributedString(string: text, attributes: attrs)
    }
    
    private nonisolated func makeSubtitleAttrString(_ text: String, settings: ReaderSettings, theme: ReaderTheme, isTranslated: Bool = false) -> NSMutableAttributedString {
        let font = getFont(settings: settings, size: settings.fontSize * 1.2, bold: true)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center
        paragraphStyle.paragraphSpacing = settings.paragraphSpacing
        paragraphStyle.lineHeightMultiple = 1.1
        
        let textColor = isTranslated 
            ? UIColor(theme.tintColor).withAlphaComponent(0.8)
            : UIColor(theme.textColor).withAlphaComponent(0.8)
        
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle
        ]
        
        return NSMutableAttributedString(string: text, attributes: attrs)
    }
    
    private nonisolated func makeBodyAttrString(_ text: String, settings: ReaderSettings, theme: ReaderTheme, isTranslated: Bool = false) -> NSMutableAttributedString {
        let font = getFont(settings: settings, size: settings.fontSize, bold: false)
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .justified
        paragraphStyle.firstLineHeadIndent = settings.fontSize * 1.5 
        paragraphStyle.paragraphSpacing = settings.paragraphSpacing
        paragraphStyle.lineHeightMultiple = 1.0
        paragraphStyle.lineSpacing = settings.lineSpacing
        paragraphStyle.hyphenationFactor = 1.0 
        
        let textColor: UIColor
        if isTranslated {
            let tint = UIColor(theme.tintColor)
            let original = UIColor(theme.textColor)
            textColor = blendColors(original, with: tint, ratio: 0.15)
        } else {
            textColor = UIColor(theme.textColor)
        }
        
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle
        ]
        
        return NSMutableAttributedString(string: text, attributes: attrs)
    }
    
    /// Blends two colors together with a given ratio (0.0 = color1, 1.0 = color2)
    private nonisolated func blendColors(_ color1: UIColor, with color2: UIColor, ratio: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        
        color1.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        color2.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        
        return UIColor(
            red: r1 + (r2 - r1) * ratio,
            green: g1 + (g2 - g1) * ratio,
            blue: b1 + (b2 - b1) * ratio,
            alpha: a1
        )
    }
}
