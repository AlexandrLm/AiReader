import SwiftUI

struct SkeletonLoaderView: View {
    let theme: ReaderTheme
    let lineCount: Int
    var statusMessage: String?
    
    @State private var shimmerPhase: CGFloat = 0
    
    init(theme: ReaderTheme, lineCount: Int = AppConfiguration.UI.skeletonLineCount, statusMessage: String? = nil) {
        self.theme = theme
        self.lineCount = lineCount
        self.statusMessage = statusMessage
    }
    
    var body: some View {
        GeometryReader { geometry in
            let containerWidth = geometry.size.width - (ReaderTheme.horizontalPadding * 2)
            
            VStack(alignment: .leading, spacing: 16) {
                // Title skeleton
                RoundedRectangle(cornerRadius: 6)
                    .fill(shimmerGradient)
                    .frame(width: containerWidth * 0.5, height: 28)
                    .frame(maxWidth: .infinity, alignment: .center)
                
                Spacer().frame(height: 20)
                
                // Text lines skeleton
                ForEach(0..<lineCount, id: \.self) { index in
                    HStack(spacing: 0) {
                        if index % 4 == 0 {
                            Spacer().frame(width: 30)
                        }
                        
                        RoundedRectangle(cornerRadius: 4)
                            .fill(shimmerGradient)
                            .frame(height: 18)
                            .frame(maxWidth: lineWidth(for: index, containerWidth: containerWidth))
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
        }
        .onAppear { startShimmerAnimation() }
    }
    
    private func startShimmerAnimation() {
        withAnimation(
            .easeInOut(duration: 1.2)
            .repeatForever(autoreverses: true)
        ) {
            shimmerPhase = 1
        }
    }
    
    private var shimmerGradient: LinearGradient {
        let baseColor = theme.textColor.opacity(0.08)
        let highlightColor = theme.textColor.opacity(0.18)
        
        let adjustedPhase = shimmerPhase
        
        return LinearGradient(
            gradient: Gradient(stops: [
                .init(color: baseColor, location: 0),
                .init(color: baseColor, location: max(0, adjustedPhase - 0.4)),
                .init(color: highlightColor, location: adjustedPhase),
                .init(color: baseColor, location: min(1, adjustedPhase + 0.4)),
                .init(color: baseColor, location: 1)
            ].sorted { $0.location < $1.location }),
            startPoint: .leading,
            endPoint: .trailing
        )
    }
    
    private func lineWidth(for index: Int, containerWidth: CGFloat) -> CGFloat {
        // Proportional widths based on container
        let patterns: [CGFloat] = [
            1.0,    // Full width
            1.0,    // Full width
            1.0,    // Full width
            0.65,   // ~65% width (paragraph end)
            1.0,
            1.0,
            0.45,   // ~45% width (short line)
            1.0,
            1.0,
            1.0,
            0.55,   // ~55% width
            1.0
        ]
        let ratio = patterns[index % patterns.count]
        return ratio < 1.0 ? containerWidth * ratio : .infinity
    }
}

#Preview {
    SkeletonLoaderView(theme: .paper, statusMessage: "Loading content...")
        .background(ReaderTheme.paper.backgroundColor)
}
