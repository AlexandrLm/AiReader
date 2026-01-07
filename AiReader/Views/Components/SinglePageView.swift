//
//  SinglePageView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/06.
//

import SwiftUI

struct ContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct SinglePageView: View {
    let page: Page
    let theme: ReaderTheme
    let fontSize: Double
    let fontDesign: ReaderFont
    let lineSpacing: Double
    let paragraphSpacing: Double
    let width: CGFloat
    
    // New Params
    let totalPages: Int
    @ObservedObject var translationManager: TranslationManager
    let showTranslationMode: Bool
    let parallelMode: Bool
    
    @State private var contentHeight: CGFloat = 0
    
    var body: some View {
        GeometryReader { geo in
            let availableHeight = geo.size.height
            // Calculate scale if content overflows
            let scale = (contentHeight > availableHeight && contentHeight > 0)
                ? max(availableHeight / contentHeight, 0.7) 
                : 1.0
            
            VStack(alignment: .leading, spacing: 0) {
                ForEach(page.items) { item in
                    // Pre-calculate logic vars
                    let isHeader = item.type == .header
                    let translation = showTranslationMode ? translationManager.translations[item.paragraphId] : nil
                    let hasTranslation = (translation != nil && !translation!.isEmpty)
                    
                    Group {
                         if showTranslationMode && parallelMode && hasTranslation {
                             // Parallel
                             VStack(alignment: .leading, spacing: 4) {
                                 let originalStyled = makeStyledString(content: item.content, type: item.type, fontSize: fontSize * 0.9, color: theme.textColor.opacity(0.6))
                                 JustifiedText(attributedText: originalStyled)
                                 
                                 let transStyled = makeStyledString(content: translation!, type: item.type, fontSize: fontSize, color: theme.textColor)
                                 JustifiedText(attributedText: transStyled)
                             }
                        } else {
                            // Single (Original or Translation)
                            let textToShow = (hasTranslation && !parallelMode) ? translation! : item.content
                            let color = isHeader ? theme.textColor : (item.type == .subtitle ? theme.textColor.opacity(0.9) : theme.textColor)
                            
                            let styled = makeStyledString(content: textToShow, type: item.type, fontSize: fontSize, color: color)
                            JustifiedText(attributedText: styled)
                        }
                    }
                    .padding(.bottom, isHeader ? 0 : paragraphSpacing)
                }
                
                Spacer(minLength: 0)
                
                // Page Number
                HStack {
                    Spacer()
                    Text("\(page.index + 1) из \(totalPages)")
                        .font(.caption2)
                        .foregroundStyle(theme.textColor.opacity(0.5))
                    Spacer()
                }
                .padding(.top, 5) // Tightened
                .padding(.bottom, 10) // Tightened
            }
            .padding(.horizontal, 20)
            .padding(.top, 50) // Increased to safely clear status bar/notch
            .background(
                 GeometryReader { proxy in
                    Color.clear
                        .preference(key: ContentHeightKey.self, value: proxy.size.height)
                 }
            )
            .frame(width: geo.size.width)
            .scaleEffect(scale, anchor: .top)
            .animation(.easeInOut(duration: 0.2), value: scale)
        }
        .onPreferenceChange(ContentHeightKey.self) { height in
            self.contentHeight = height
        }
        .background(theme.backgroundColor)
    }
    
    // Helper to separate styling logic
    private func makeStyledString(content: String, type: ParagraphType, fontSize: Double, color: Color) -> NSAttributedString {
        let cleanContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Smart Alignment Heuristic for Single Page View as well
        var alignment: NSTextAlignment = .justified
        if type == .header {
            alignment = .center
        } else if type == .subtitle {
             alignment = .center
        } else if cleanContent.count < 60 {
            alignment = .left
        }
        
        let attrs = TextAttributes.getAttributes(
            for: type,
            fontSize: fontSize,
            fontDesign: fontDesign,
            lineSpacing: lineSpacing,
            paragraphSpacing: paragraphSpacing,
            alignment: alignment
        )
        let styled = NSMutableAttributedString(string: cleanContent, attributes: attrs)
        styled.addAttribute(.foregroundColor, value: UIColor(color), range: NSRange(location: 0, length: styled.length))
        return styled
    }
}
