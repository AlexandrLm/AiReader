//
//  SkeletonLoaderView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/11.
//  Updated: 2026/01/11 - Added status message support
//

import SwiftUI

/// A shimmer skeleton loader that mimics text lines loading
/// 
/// Improvements (2026-01-11):
/// - Added optional status message for informative loading states
struct SkeletonLoaderView: View {
    let theme: ReaderTheme
    let lineCount: Int
    var statusMessage: String?
    
    @State private var shimmerOffset: CGFloat = -1
    
    init(theme: ReaderTheme, lineCount: Int = 12, statusMessage: String? = nil) {
        self.theme = theme
        self.lineCount = lineCount
        self.statusMessage = statusMessage
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header skeleton
            RoundedRectangle(cornerRadius: 4)
                .fill(shimmerGradient)
                .frame(width: 200, height: 28)
                .frame(maxWidth: .infinity, alignment: .center)
            
            Spacer().frame(height: 20)
            
            // Text lines skeleton
            ForEach(0..<lineCount, id: \.self) { index in
                HStack(spacing: 0) {
                    // First-line indent simulation
                    if index % 4 == 0 {
                        Spacer().frame(width: 30)
                    }
                    
                    RoundedRectangle(cornerRadius: 4)
                        .fill(shimmerGradient)
                        .frame(height: 18)
                        .frame(maxWidth: lineWidth(for: index))
                }
            }
            
            // Status message
            if let message = statusMessage, !message.isEmpty {
                HStack {
                    Spacer()
                    Text(message)
                        .font(.caption)
                        .foregroundColor(theme.textColor.opacity(0.5))
                    Spacer()
                }
                .padding(.top, 12)
                .transition(.opacity)
            }
            
            Spacer()
        }
        .padding(.horizontal, ReaderTheme.horizontalPadding)
        .padding(.top, 60)
        .onAppear {
            withAnimation(
                .linear(duration: 1.5)
                .repeatForever(autoreverses: false)
            ) {
                shimmerOffset = 1
            }
        }
    }
    
    private var shimmerGradient: LinearGradient {
        let baseColor = theme.textColor.opacity(0.1)
        let highlightColor = theme.textColor.opacity(0.2)
        
        return LinearGradient(
            gradient: Gradient(stops: [
                .init(color: baseColor, location: 0),
                .init(color: baseColor, location: max(0, shimmerOffset - 0.3)),
                .init(color: highlightColor, location: shimmerOffset),
                .init(color: baseColor, location: min(1, shimmerOffset + 0.3)),
                .init(color: baseColor, location: 1)
            ].sorted { $0.location < $1.location }),
            startPoint: .leading,
            endPoint: .trailing
        )
    }
    
    private func lineWidth(for index: Int) -> CGFloat {
        // Vary line widths for natural appearance
        let patterns: [CGFloat] = [.infinity, .infinity, .infinity, 250, .infinity, .infinity, 180, .infinity, .infinity, .infinity, 220, .infinity]
        return patterns[index % patterns.count]
    }
}

#Preview {
    SkeletonLoaderView(theme: .paper, statusMessage: "Верстка 1234 параграфов...")
        .background(ReaderTheme.paper.backgroundColor)
}

