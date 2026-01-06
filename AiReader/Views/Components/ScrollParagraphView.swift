//
//  ScrollParagraphView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import SwiftUI

struct ScrollParagraphView: View {
    let paragraph: Paragraph
    let theme: ReaderTheme
    let fontSize: Double
    let fontDesign: ReaderFont
    let lineSpacing: Double
    let paragraphSpacing: Double
    let translatedText: String?
    let isLoadingTranslation: Bool
    
    let showTranslationMode: Bool
    let parallelMode: Bool
    let width: CGFloat
    let translationManager: TranslationManager
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            
            let textToShow = (translatedText != nil && !translatedText!.isEmpty) ? translatedText! : paragraph.content
            let isHeader = paragraph.type == .header
            let isSubtitle = paragraph.type == .subtitle
            let textColor = isHeader ? theme.textColor : theme.textColor.opacity(0.9)
            
            if isHeader || isSubtitle {
                // Headers are usually center aligned or strictly left
                Text(textToShow)
                    .font(getFont())
                    .foregroundColor(textColor)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    // Visual "New Page": Add significant top padding
                    .padding(.top, isHeader ? 60 : 30) // More padding for headers
                    .padding(.bottom, 20)
            } else {
                if isLoadingTranslation && translatedText == nil {
                    // Shimmer Effect instead of simple spinner
                    RoundedRectangle(cornerRadius: 4)
                        .fill(theme.textColor.opacity(0.1))
                        .frame(height: 20)
                        .padding(.vertical, 2)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(theme.textColor.opacity(0.1))
                        .frame(height: 20)
                        .padding(.vertical, 2)
                        .padding(.trailing, 40)
                        
                } else if showTranslationMode && translatedText == nil && !translationManager.isTranslating {
                    // Translation Failed or Missing -> Show Original with warning style
                    JustifiedText(
                        text: paragraph.content,
                        fontSize: fontSize,
                        fontDesign: fontDesign,
                        lineSpacing: lineSpacing,
                        textColor: theme.textColor.opacity(0.7),
                        width: width
                    )
                    .padding(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.orange.opacity(0.3), lineWidth: 1)
                    )
                } else if showTranslationMode && parallelMode && (translatedText != nil && !translatedText!.isEmpty) {
                    VStack(alignment: .leading, spacing: 12) {
                        JustifiedText(
                            text: paragraph.content,
                            fontSize: fontSize * 0.9,
                            fontDesign: fontDesign,
                            lineSpacing: lineSpacing,
                            textColor: theme.textColor.opacity(0.6),
                            width: width
                        )
                        
                        Divider().opacity(0.2)
                        
                        JustifiedText(
                            text: translatedText!,
                            fontSize: fontSize,
                            fontDesign: fontDesign,
                            lineSpacing: lineSpacing,
                            textColor: theme.textColor,
                            width: width
                        )
                    }
                    .padding(12)
                    .background(theme.textColor.opacity(0.03))
                    .cornerRadius(8)
                    
                } else {
                    // Normal Text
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
        .frame(maxWidth: .infinity, alignment: paragraph.type == .header ? .center : .leading)
        .padding(.horizontal, 20)
        .padding(.bottom, paragraph.type == .header ? 20 : paragraphSpacing)
    }
    
    private func getFont() -> Font {
        switch paragraph.type {
        case .header: return .system(size: fontSize * 1.5, weight: .bold, design: fontDesign.design)
        case .subtitle: return .system(size: fontSize * 1.2, weight: .semibold, design: fontDesign.design)
        default: return .system(size: fontSize, weight: .regular, design: fontDesign.design)
        }
    }
}
