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
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(page.items) { item in
                let isHeader = item.type == .header
                let isSubtitle = item.type == .subtitle
                let textColor = isHeader ? theme.textColor : theme.textColor.opacity(0.9)
                
                Group {
                    if isHeader || isSubtitle {
                        Text(item.content)
                            .font(getFont(for: item.type))
                            .foregroundColor(textColor)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.bottom, 20)
                    } else {
                        JustifiedText(
                            text: item.content,
                            fontSize: fontSize,
                            fontDesign: fontDesign,
                            lineSpacing: lineSpacing,
                            textColor: theme.textColor,
                            width: width
                        )
                    }
                }
                .padding(.bottom, isHeader ? 0 : paragraphSpacing)
            }
            Spacer() // Push content to top
            
            // Page Number
            HStack {
                Spacer()
                Text("\(page.index + 1)")
                    .font(.caption2)
                    .foregroundStyle(theme.textColor.opacity(0.5))
                Spacer()
            }
            .padding(.top, 8)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20) // Top margin
        .padding(.bottom, 20) // Bottom margin for page number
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
