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
                    let isHeader = item.type == .header
                    let isSubtitle = item.type == .subtitle
                    let textColor = isHeader ? theme.textColor : theme.textColor.opacity(0.9)
                    
                    // Translation Logic
                    let translation = showTranslationMode ? translationManager.translations[item.paragraphId] : nil
                    let textToShow = (translation != nil && !translation!.isEmpty && !parallelMode) ? translation! : item.content
                    
                    Group {
                        if isHeader || isSubtitle {
                            Text(textToShow)
                                .font(getFont(for: item.type))
                                .foregroundColor(textColor)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity)
                                .padding(.bottom, 20)
                        } else {
                            if showTranslationMode && parallelMode && (translation != nil && !translation!.isEmpty) {
                                // Parallel Mode (Simple Stack)
                                VStack(alignment: .leading, spacing: 4) {
                                    JustifiedText(
                                        text: item.content,
                                        fontSize: fontSize * 0.9,
                                        fontDesign: fontDesign,
                                        lineSpacing: lineSpacing,
                                        textColor: theme.textColor.opacity(0.6),
                                        width: width
                                    )
                                    
                                    JustifiedText(
                                        text: translation!,
                                        fontSize: fontSize,
                                        fontDesign: fontDesign,
                                        lineSpacing: lineSpacing,
                                        textColor: theme.textColor,
                                        width: width
                                    )
                                }
                                
                            } else {
                                 // Regular Text (Original or Translated)
                                JustifiedText(
                                    text: textToShow,
                                    fontSize: fontSize,
                                    fontDesign: fontDesign,
                                    lineSpacing: lineSpacing,
                                    textColor: theme.textColor,
                                    width: width
                                )
                            }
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
            .padding(.top, 30) // Minimal top padding (Reduced from 40)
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
    
    private func getFont(for type: ParagraphType) -> Font {
        switch type {
        case .header: return .system(size: fontSize * 1.5, weight: .bold, design: fontDesign.design)
        case .subtitle: return .system(size: fontSize * 1.2, weight: .semibold, design: fontDesign.design)
        default: return .system(size: fontSize, weight: .regular, design: fontDesign.design)
        }
    }
}
