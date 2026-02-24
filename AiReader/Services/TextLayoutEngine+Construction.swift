import UIKit
import NaturalLanguage
import os

// MARK: - Text Construction & Styling

extension TextLayoutEngine {
    
    nonisolated func constructAttributedText(
        from content: BookContent,
        fontSize: Double,
        fontDesign: ReaderFont,
        lineSpacing: Double,
        paragraphSpacing: Double,
        theme: ReaderTheme,
        translations: [UUID: String],
        displayMode: TranslationDisplayMode = .replace,
        glossary: [String: String] = [:],
        lemmaMap: [String: String],
        binaries: [String: Data] = [:],
        contentWidth: CGFloat = 300,
        searchQuery: String? = nil,
        annotations: [UUID: [AnnotationHighlight]] = [:]
    ) -> (NSAttributedString, [UUID: Int], [NSRange]) {
        let result = NSMutableAttributedString()
        var indexMap: [UUID: Int] = [:]
        var paragraphRanges: [NSRange] = []
        
        let styles = LayoutStyles(fontSize: fontSize, fontDesign: fontDesign, lineSpacing: lineSpacing, paragraphSpacing: paragraphSpacing)
        
        result.beginEditing()
        
        for (index, paragraph) in content.paragraphs.enumerated() {
            indexMap[paragraph.id] = index
            let startLocation = result.length
            
            let paraString = createStyledParagraph(
                paragraph: paragraph,
                translation: translations[paragraph.id],
                styles: styles,
                theme: theme,
                displayMode: displayMode,
                glossary: glossary,
                lemmaMap: lemmaMap,
                binaries: binaries,
                contentWidth: contentWidth,
                searchQuery: searchQuery,
                annotations: annotations[paragraph.id] ?? []
            )
            
            result.append(paraString)
            paragraphRanges.append(NSRange(location: startLocation, length: paraString.length))
            
            let attributes = paraString.length > 0 ? paraString.attributes(at: 0, effectiveRange: nil) : [:]
            let separator = NSAttributedString(string: "\n", attributes: attributes)
            result.append(separator)
        }
        
        result.endEditing()
        
        return (result, indexMap, paragraphRanges)
    }
    
    nonisolated func createStyledParagraph(
        paragraph: Paragraph,
        translation: String?,
        styles: LayoutStyles,
        theme: ReaderTheme,
        displayMode: TranslationDisplayMode = .replace,
        glossary: [String: String] = [:],
        lemmaMap: [String: String] = [:],
        binaries: [String: Data] = [:],
        contentWidth: CGFloat = 300,
        searchQuery: String? = nil,
        annotations: [AnnotationHighlight] = []
    ) -> NSMutableAttributedString {
        let hasTranslation = translation != nil
        
        var resultString: NSMutableAttributedString
        
        // Determine what to display based on mode
        switch displayMode {
        case .off:
            resultString = createSingleParagraph(
                text: paragraph.content,
                type: paragraph.type,
                paragraphId: paragraph.id,
                isTranslated: false,
                styles: styles,
                theme: theme
            )
            
        case .replace:
            let displayText = translation ?? paragraph.content
            resultString = createSingleParagraph(
                text: displayText,
                type: paragraph.type,
                paragraphId: paragraph.id,
                isTranslated: hasTranslation,
                styles: styles,
                theme: theme
            )
            
        case .parallel:
            // Show both: original (smaller, grey) + translation (normal)
            if let translatedText = translation {
                resultString = createParallelParagraph(
                    original: paragraph.content,
                    translation: translatedText,
                    type: paragraph.type,
                    paragraphId: paragraph.id,
                    styles: styles,
                    theme: theme
                )
            } else {
                resultString = createSingleParagraph(
                    text: paragraph.content,
                    type: paragraph.type,
                    paragraphId: paragraph.id,
                    isTranslated: false,
                    styles: styles,
                    theme: theme
                )
            }
        }
        
        // Process inline markers (Notes and Images)
        processInlineContent(in: resultString, binaries: binaries, contentWidth: contentWidth, theme: theme, styles: styles)
        
        // Apply Glossary Highlighting
        applyGlossaryHighlighting(to: resultString, glossary: glossary, lemmaMap: lemmaMap, theme: theme, styles: styles)
        
        // Apply Search Highlighting
        if let query = searchQuery, !query.isEmpty {
            applySearchHighlighting(to: resultString, query: query, theme: theme)
        }
        
        // Apply Annotation Highlighting
        if !annotations.isEmpty {
            applyAnnotationHighlighting(to: resultString, annotations: annotations, theme: theme)
        }
        
        return resultString
    }
    
    // MARK: - Inline Content Processing
    
    // Helper to process {{note:...}} and {{image:...}}
    nonisolated func processInlineContent(
        in attributedString: NSMutableAttributedString,
        binaries: [String: Data],
        contentWidth: CGFloat,
        theme: ReaderTheme,
        styles: LayoutStyles
    ) {
        let text = attributedString.string as NSString
        
        // 1. Process Images: {{image:ID}}
        // We iterate backwards to avoiding invalidating ranges
        let imagePattern = "\\{\\{image:([^}]+)\\}\\}"
        do {
            let regex = try NSRegularExpression(pattern: imagePattern)
            let matches = regex.matches(in: String(text), range: NSRange(location: 0, length: text.length))
            
            for match in matches.reversed() {
                let fullRange = match.range
                if fullRange.location != NSNotFound, let idRange = Range(match.range(at: 1), in: String(text)) {
                    let imageId = String(String(text)[idRange])
                    
                    if let imageData = binaries[imageId], let image = UIImage(data: imageData) {
                        let attachment = NSTextAttachment()
                        attachment.image = image
                        
                        // Resize image to fit content width while maintaining aspect ratio
                        let originalSize = image.size
                        let scaleFactor = min(1.0, (contentWidth - 20) / originalSize.width)
                        let newSize = CGSize(width: originalSize.width * scaleFactor, height: originalSize.height * scaleFactor)
                        attachment.bounds = CGRect(origin: .zero, size: newSize)
                        
                        let attrString = NSAttributedString(attachment: attachment)
                        
                        let replacement = NSMutableAttributedString(string: "\n")
                        replacement.append(attrString)
                        replacement.append(NSAttributedString(string: "\n"))
                        
                        // Copy existing paragraph style from replaced text to maintain alignment
                         attributedString.enumerateAttributes(in: NSRange(location: fullRange.location, length: 1), options: []) { attributes, _, _ in
                             replacement.addAttributes(attributes, range: NSRange(location: 0, length: replacement.length))
                         }
                        
                        attributedString.replaceCharacters(in: fullRange, with: replacement)
                    } else {
                        // Image not found, remove marker
                        attributedString.replaceCharacters(in: fullRange, with: "")
                    }
                }
            }
        } catch {
            Log.layout.error("Failed to create image regex: \(error.localizedDescription)")
        }
        
        // 2. Process Notes: {{note:ID|TEXT}}
        let textAfterImages = attributedString.string as NSString // Refresh string after image edits
        let notePattern = "\\{\\{note:([^|]+)\\|([^}]+)\\}\\}"
        
        do {
             let regex = try NSRegularExpression(pattern: notePattern)
             let matches = regex.matches(in: String(textAfterImages), range: NSRange(location: 0, length: textAfterImages.length))
             
             for match in matches.reversed() {
                 let fullRange = match.range
                 if fullRange.location != NSNotFound,
                    let idRange = Range(match.range(at: 1), in: String(textAfterImages)),
                    let contentRange = Range(match.range(at: 2), in: String(textAfterImages)) {
                     
                     let noteId = String(String(textAfterImages)[idRange])
                     let noteText = String(String(textAfterImages)[contentRange])
                     
                     let replacement = NSMutableAttributedString(string: noteText)
                     
                     let attributes: [NSAttributedString.Key: Any] = [
                        .footnoteId: noteId,
                        .foregroundColor: theme.uiTintColor,
                        .baselineOffset: 3, // Superscript effect
                        .font: styles.bodyFont.withSize(styles.bodyFont.pointSize * 0.8)
                     ]
                     
                     replacement.addAttributes(attributes, range: NSRange(location: 0, length: replacement.length))
                     
                      // Copy Paragraph Style
                      attributedString.enumerateAttributes(in: NSRange(location: fullRange.location, length: 1), options: []) { originalAttrs, _, _ in
                          if let paraStyle = originalAttrs[.paragraphStyle] {
                              replacement.addAttribute(.paragraphStyle, value: paraStyle, range: NSRange(location: 0, length: replacement.length))
                          }
                      }
                     
                     attributedString.replaceCharacters(in: fullRange, with: replacement)
                 }
             }
        } catch {
             Log.layout.error("Failed to create note regex: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Search & Glossary Highlighting
    
    nonisolated func applySearchHighlighting(to attributedString: NSMutableAttributedString, query: String, theme: ReaderTheme) {
        let text = attributedString.string
        // Simple case-insensitive search
        var searchRange = text.startIndex..<text.endIndex
        
        while let matchRange = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], range: searchRange) {
             let nsRange = NSRange(matchRange, in: text)
             
             let highlightColor = UIColor.systemYellow.withAlphaComponent(0.4)
             
             attributedString.addAttribute(.backgroundColor, value: highlightColor, range: nsRange)
             attributedString.addAttribute(.searchHighlight, value: true, range: nsRange)
             
             // Move to next
             if matchRange.upperBound < text.endIndex {
                 searchRange = matchRange.upperBound..<text.endIndex
             } else {
                 break
             }
        }
    }
    
    nonisolated func applyGlossaryHighlighting(
        to attributedString: NSMutableAttributedString,
        glossary: [String: String],
        lemmaMap: [String: String],
        theme: ReaderTheme,
        styles: LayoutStyles
    ) {
        guard !glossary.isEmpty else { return }
        
        let text = attributedString.string
        let range = NSRange(location: 0, length: text.utf16.count)
        
        // 1. Lemma-based matching for single words (case-insensitive)
        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = text
        
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lemma, options: [.omitPunctuation, .omitWhitespace]) { tag, tokenRange in
            let word = String(text[tokenRange]).lowercased()
            let lemma = tag?.rawValue.lowercased() ?? word
            
            // Check if either word itself or its lemma is in our map
            if let originalTerm = lemmaMap[lemma] ?? lemmaMap[word] {
                let matchRange = NSRange(tokenRange, in: text)
                applyStyle(to: attributedString, range: matchRange, term: originalTerm, theme: theme, styles: styles)
            }
            return true
        }
        
        // 2. Regex-based fallback for multi-word phrases or terms with specific requirements
        for (term, translation) in glossary {
            let isPhrase = term.contains(" ") || translation.contains(" ")
            if !isPhrase { continue }
            
            let patterns = [
                "\\b\(NSRegularExpression.escapedPattern(for: term))\\b",
                "\\b\(NSRegularExpression.escapedPattern(for: translation))\\b"
            ]
            
            for pattern in patterns {
                do {
                    let regex = try NSRegularExpression(pattern: pattern, options: .caseInsensitive)
                    regex.enumerateMatches(in: text, options: [], range: range) { result, _, _ in
                        guard let matchRange = result?.range else { return }
                        applyStyle(to: attributedString, range: matchRange, term: term, theme: theme, styles: styles)
                    }
                } catch {
                    Log.layout.error("Failed to create glossary regex for term \(term): \(error.localizedDescription)")
                    continue
                }
            }
        }
    }
    
    nonisolated func applyStyle(to attributedString: NSMutableAttributedString, range: NSRange, term: String, theme: ReaderTheme, styles: LayoutStyles) {
        // Only apply if not already highlighted as glossary (avoid double highlights)
        if attributedString.attribute(.glossaryTerm, at: range.location, effectiveRange: nil) != nil {
            return
        }

        let currentFont = attributedString.attribute(.font, at: range.location, effectiveRange: nil) as? UIFont
        
        if let font = currentFont {
            if let boldDescriptor = font.fontDescriptor.withSymbolicTraits(.traitBold) {
                let boldFont = UIFont(descriptor: boldDescriptor, size: font.pointSize)
                attributedString.addAttribute(.font, value: boldFont, range: range)
            } else {
                attributedString.addAttribute(.font, value: styles.boldBodyFont.withSize(font.pointSize), range: range)
            }
        }
        
        attributedString.addAttribute(.glossaryTerm, value: term, range: range)
        
        let highlightColor = theme.uiTintColor.withAlphaComponent(0.25)
        attributedString.addAttribute(.backgroundColor, value: highlightColor, range: range)
        
        attributedString.addAttribute(.underlineStyle, value: NSUnderlineStyle.thick.rawValue, range: range)
        attributedString.addAttribute(.underlineColor, value: theme.uiTintColor.withAlphaComponent(0.6), range: range)
    }
    
    // MARK: - Annotation Highlighting
    
    nonisolated func applyAnnotationHighlighting(
        to attributedString: NSMutableAttributedString,
        annotations: [AnnotationHighlight],
        theme: ReaderTheme
    ) {
        let text = attributedString.string
        let textLength = (text as NSString).length
        
        let isDarkTheme: Bool = {
            switch theme {
            case .solarized, .nord, .dark, .black: return true
            default: return false
            }
        }()
        
        for annotation in annotations {
            let location = annotation.rangeLocation
            let length = annotation.rangeLength
            
            // Validate range is within text bounds
            guard location >= 0, length > 0, location + length <= textLength else { continue }
            
            let range = NSRange(location: location, length: length)
            
            let bgColor = isDarkTheme ? annotation.color.uiColorDark : annotation.color.uiColor
            attributedString.addAttribute(.backgroundColor, value: bgColor, range: range)
            attributedString.addAttribute(.annotationId, value: annotation.annotationId, range: range)
        }
    }
    
    // MARK: - Paragraph Builders
    
    /// Creates a single styled paragraph (for off/replace modes)
    nonisolated func createSingleParagraph(
        text: String,
        type: ParagraphType,
        paragraphId: UUID,
        isTranslated: Bool,
        styles: LayoutStyles,
        theme: ReaderTheme
    ) -> NSMutableAttributedString {
        var paraString: NSMutableAttributedString
        
        switch type {
        case .header:
            paraString = makeHeaderAttrString(text, styles: styles, theme: theme, isTranslated: isTranslated)
        case .subtitle:
            paraString = makeSubtitleAttrString(text, styles: styles, theme: theme, isTranslated: isTranslated)
        case .text:
            paraString = makeBodyAttrString(text, styles: styles, theme: theme, isTranslated: isTranslated)
        }
        
        let fullRange = NSRange(location: 0, length: paraString.length)
        paraString.addAttribute(.paragraphId, value: paragraphId, range: fullRange)
        
        if isTranslated {
            paraString.addAttribute(.isTranslated, value: true, range: fullRange)
        }
        
        return paraString
    }
    
    /// Creates a parallel paragraph with original (small, grey) + translation (normal)
    nonisolated func createParallelParagraph(
        original: String,
        translation: String,
        type: ParagraphType,
        paragraphId: UUID,
        styles: LayoutStyles,
        theme: ReaderTheme
    ) -> NSMutableAttributedString {
        let result = NSMutableAttributedString()
        
        // Original text styling - smaller and grey
        let mainFont: UIFont
        switch type {
        case .header: mainFont = styles.headerFont
        case .subtitle: mainFont = styles.subtitleFont
        case .text: mainFont = styles.bodyFont
        }
        
        // Derive original font (0.75x scale)
        let originalFontSize = mainFont.pointSize * 0.75
        let originalFont = mainFont.withSize(originalFontSize)
        let originalColor = theme.uiTextColor.withAlphaComponent(0.5)
        
        let originalStyle = NSMutableParagraphStyle()
        originalStyle.alignment = type == .header || type == .subtitle ? .center : .justified
        originalStyle.paragraphSpacing = 4
        originalStyle.lineSpacing = styles.bodyStyle.lineSpacing * 0.8
        
        if type == .text {
            originalStyle.firstLineHeadIndent = originalFontSize * 1.5
        }
        
        let originalAttrs: [NSAttributedString.Key: Any] = [
            .font: originalFont,
            .foregroundColor: originalColor,
            .paragraphStyle: originalStyle
        ]
        
        let originalStr = NSAttributedString(string: original + "\n", attributes: originalAttrs)
        result.append(originalStr)
        
        // Translation text styling - normal with slight tint
        let translationFont = mainFont
        let translationColor = blendColors(theme.uiTextColor, with: theme.uiTintColor, ratio: 0.15)
        
        let translationStyle: NSParagraphStyle
        switch type {
        case .header: translationStyle = styles.headerStyle
        case .subtitle: translationStyle = styles.subtitleStyle
        case .text: translationStyle = styles.bodyStyle
        }
        
        let translationAttrs: [NSAttributedString.Key: Any] = [
            .font: translationFont,
            .foregroundColor: translationColor,
            .paragraphStyle: translationStyle
        ]
        
        let translationStr = NSAttributedString(string: translation, attributes: translationAttrs)
        result.append(translationStr)
        
        // Add paragraph ID and translated marker to entire range
        let fullRange = NSRange(location: 0, length: result.length)
        result.addAttribute(.paragraphId, value: paragraphId, range: fullRange)
        result.addAttribute(.isTranslated, value: true, range: fullRange)
        
        return result
    }
    
    // MARK: - Attributed String Helpers
    
    nonisolated func makeHeaderAttrString(_ text: String, styles: LayoutStyles, theme: ReaderTheme, isTranslated: Bool = false) -> NSMutableAttributedString {
        let font = styles.headerFont
        let paragraphStyle = styles.headerStyle
        
        let textColor = isTranslated 
            ? theme.uiTintColor.withAlphaComponent(0.9)
            : theme.uiTextColor
        
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle
        ]
        
        return NSMutableAttributedString(string: text, attributes: attrs)
    }
    
    nonisolated func makeSubtitleAttrString(_ text: String, styles: LayoutStyles, theme: ReaderTheme, isTranslated: Bool = false) -> NSMutableAttributedString {
        let font = styles.subtitleFont
        let paragraphStyle = styles.subtitleStyle
        
        let textColor = isTranslated 
            ? theme.uiTintColor.withAlphaComponent(0.8)
            : theme.uiTextColor.withAlphaComponent(0.8)
        
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle
        ]
        
        return NSMutableAttributedString(string: text, attributes: attrs)
    }
    
    nonisolated func makeBodyAttrString(_ text: String, styles: LayoutStyles, theme: ReaderTheme, isTranslated: Bool = false) -> NSMutableAttributedString {
        let font = styles.bodyFont
        let paragraphStyle = styles.bodyStyle
        
        let textColor: UIColor
        if isTranslated {
            let tint = theme.uiTintColor
            let original = theme.uiTextColor
            textColor = blendColors(original, with: tint, ratio: 0.15)
        } else {
            textColor = theme.uiTextColor
        }
        
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle
        ]
        
        return NSMutableAttributedString(string: text, attributes: attrs)
    }
    
    nonisolated func blendColors(_ color1: UIColor, with color2: UIColor, ratio: CGFloat) -> UIColor {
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

    nonisolated func prepareGlossaryLemmas(from glossary: [String: String]) -> [String: String] {
        let tagger = NLTagger(tagSchemes: [.lemma])
        var lemmaMap: [String: String] = [:]
        
        for (term, translation) in glossary {
            // We only lemmatize single words for primary matching
            // For phrases, we rely on regex fallback in applyGlossaryHighlighting
            let items = [term, translation]
            for item in items {
                if item.count < 2 || item.contains(" ") { continue }
                
                tagger.string = item
                let (tag, _) = tagger.tag(at: item.startIndex, unit: .word, scheme: .lemma)
                let lemma = tag?.rawValue.lowercased() ?? item.lowercased()
                lemmaMap[lemma] = term // Map back to original glossary key
            }
        }
        return lemmaMap
    }
}
