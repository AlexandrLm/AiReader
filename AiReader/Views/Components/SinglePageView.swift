//
//  SinglePageView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/06.
//

import SwiftUI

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
    
    var body: some View {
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
                            // Note: This might overflow the page layout, but better than nothing
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.content)
                                    .font(getFont(for: .text).weight(.light))
                                    .foregroundColor(theme.textColor.opacity(0.6))
                                    .lineLimit(nil)
                                
                                Text(translation!)
                                    .font(getFont(for: .text))
                                    .foregroundColor(theme.textColor)
                                    .lineLimit(nil)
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
            Spacer() // Push content to top
            
            // Page Number
            HStack {
                Spacer()
                Text("\(page.index + 1) из \(totalPages)")
                    .font(.caption2)
                    .foregroundStyle(theme.textColor.opacity(0.5))
                Spacer()
            }
            .padding(.top, 8)
        }
        .padding(.horizontal, 20)
        .padding(.top, 50) // Increased top margin to clear status bar/notch
        .padding(.bottom, 30) // Increased bottom margin
        .background(theme.backgroundColor) // Ensure background fills page
    }
    
    private func getFont(for type: ParagraphType) -> Font {
        switch type {
        case .header: return .system(size: fontSize * 1.5, weight: .bold, design: fontDesign.design)
        case .subtitle: return .system(size: fontSize * 1.2, weight: .semibold, design: fontDesign.design)
        default: return .system(size: fontSize, weight: .regular, design: fontDesign.design)
        }
    }
}
