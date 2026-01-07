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
        // Pre-calculate state variables outside the ViewBuilder to avoid compiler confusion
        let translation = (showTranslationMode && !isLoadingTranslation) ? translatedText : nil
        let hasTranslation = (translation != nil && !translation!.isEmpty)
        let isHeader = paragraph.type == .header
        let isSubtitle = paragraph.type == .subtitle
        let textColor = isHeader ? theme.textColor : theme.textColor.opacity(0.9)
        
        VStack(alignment: .leading, spacing: 6) {
            
            if isHeader || isSubtitle {
                // Headers
                headerView(content: paragraph.content, type: paragraph.type, fontSize: fontSize, color: textColor, isHeader: isHeader)
            } else {
                if isLoadingTranslation && translatedText == nil {
                     // Loading
                     loadingPlaceholder()
                } else if showTranslationMode && translatedText == nil && !translationManager.isTranslating {
                    // Failed / Missing
                    errorView(content: paragraph.content, type: paragraph.type)
                } else if showTranslationMode && parallelMode && hasTranslation {
                    // Parallel
                    parallelView(original: paragraph.content, translation: translation!, type: paragraph.type)
                } else {
                    // Normal
                    let textToShow = (hasTranslation && !parallelMode) ? translation! : paragraph.content
                    normalView(content: textToShow, type: paragraph.type)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: paragraph.type == .header ? .center : .leading)
        .padding(.horizontal, 20)
        .padding(.bottom, paragraph.type == .header ? 20 : paragraphSpacing)
    }
    
    // MARK: - Subviews
    
    private func headerView(content: String, type: ParagraphType, fontSize: Double, color: Color, isHeader: Bool) -> some View {
        let styled = makeStyledString(content: content, type: type, fontSize: fontSize, color: color)
        return JustifiedText(attributedText: styled)
            .frame(maxWidth: .infinity)
            .padding(.top, isHeader ? 60 : 30)
            .padding(.bottom, 20)
    }
    
    private func loadingPlaceholder() -> some View {
        Group {
            RoundedRectangle(cornerRadius: 4)
                .fill(theme.textColor.opacity(0.1))
                .frame(height: 20)
                .padding(.vertical, 2)
            RoundedRectangle(cornerRadius: 4)
                .fill(theme.textColor.opacity(0.1))
                .frame(height: 20)
                .padding(.vertical, 2)
                .padding(.trailing, 40)
        }
    }
    
    private func errorView(content: String, type: ParagraphType) -> some View {
        let styled = makeStyledString(content: content, type: type, fontSize: fontSize, color: theme.textColor.opacity(0.7))
        return JustifiedText(attributedText: styled)
            .padding(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.orange.opacity(0.3), lineWidth: 1)
            )
    }
    
    private func parallelView(original: String, translation: String, type: ParagraphType) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            let originalStyled = makeStyledString(content: original, type: type, fontSize: fontSize * 0.9, color: theme.textColor.opacity(0.6))
            JustifiedText(attributedText: originalStyled)
            
            Divider().opacity(0.2)
            
            let transStyled = makeStyledString(content: translation, type: type, fontSize: fontSize, color: theme.textColor)
            JustifiedText(attributedText: transStyled)
        }
        .padding(12)
        .background(theme.textColor.opacity(0.03))
        .cornerRadius(8)
    }
    
    private func normalView(content: String, type: ParagraphType) -> some View {
        let styled = makeStyledString(content: content, type: type, fontSize: fontSize, color: theme.textColor)
        return JustifiedText(attributedText: styled)
    }
    
    // Helper to avoid Void returns in ViewBuilder
    private func makeStyledString(content: String, type: ParagraphType, fontSize: Double, color: Color) -> NSAttributedString {
        let cleanContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Smart Alignment Heuristic
        // If the text is short (likely 1-2 lines), forcing justification looks ugly (stretching).
        // Fallback to left alignment for short texts or headers/subtitles.
        var alignment: NSTextAlignment = .justified
        if type == .header {
            alignment = .center
        } else if type == .subtitle {
             alignment = .center
        } else if cleanContent.count < 60 {
            // "Dedication", "Prologue", or short dialogue usually look better left-aligned
            // This prevents the "stretched single line" effect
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
