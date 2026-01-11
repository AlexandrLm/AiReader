import SwiftUI

struct LectioLogoView: View {
    var size: CGFloat = 44
    var color: Color = .blue
    
    var body: some View {
        GeometryReader { geometry in
            let w = geometry.size.width
            let h = geometry.size.height
            let scale = min(w, h) / 200
            
            ZStack {
                // Book Shape
                Path { path in
                    // Left Page
                    path.move(to: CGPoint(x: 100 * scale, y: 160 * scale))
                    path.addCurve(
                        to: CGPoint(x: 40 * scale, y: 160 * scale),
                        control1: CGPoint(x: 80 * scale, y: 170 * scale),
                        control2: CGPoint(x: 40 * scale, y: 160 * scale)
                    )
                    path.addLine(to: CGPoint(x: 40 * scale, y: 60 * scale))
                    path.addCurve(
                        to: CGPoint(x: 100 * scale, y: 60 * scale),
                        control1: CGPoint(x: 40 * scale, y: 60 * scale),
                        control2: CGPoint(x: 80 * scale, y: 70 * scale)
                    )
                    
                    // Right Page
                    path.move(to: CGPoint(x: 100 * scale, y: 160 * scale))
                    path.addCurve(
                        to: CGPoint(x: 160 * scale, y: 160 * scale),
                        control1: CGPoint(x: 120 * scale, y: 170 * scale),
                        control2: CGPoint(x: 160 * scale, y: 160 * scale)
                    )
                    path.addLine(to: CGPoint(x: 160 * scale, y: 60 * scale))
                    path.addCurve(
                        to: CGPoint(x: 100 * scale, y: 60 * scale),
                        control1: CGPoint(x: 160 * scale, y: 60 * scale),
                        control2: CGPoint(x: 120 * scale, y: 70 * scale)
                    )
                    
                    // Spine
                    path.move(to: CGPoint(x: 100 * scale, y: 60 * scale))
                    path.addLine(to: CGPoint(x: 100 * scale, y: 160 * scale))
                }
                .stroke(
                    LinearGradient(
                        colors: [.blue, .purple],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: 10 * scale, lineCap: .round, lineJoin: .round)
                )
                
                // AI Waveform
                Path { path in
                    path.move(to: CGPoint(x: 60 * scale, y: 110 * scale))
                    path.addCurve(
                        to: CGPoint(x: 85 * scale, y: 110 * scale),
                        control1: CGPoint(x: 70 * scale, y: 110 * scale),
                        control2: CGPoint(x: 75 * scale, y: 90 * scale)
                    )
                    path.addCurve(
                        to: CGPoint(x: 100 * scale, y: 110 * scale),
                        control1: CGPoint(x: 95 * scale, y: 130 * scale),
                        control2: CGPoint(x: 100 * scale, y: 110 * scale)
                    )
                    path.addCurve(
                        to: CGPoint(x: 125 * scale, y: 110 * scale),
                        control1: CGPoint(x: 115 * scale, y: 90 * scale),
                        control2: CGPoint(x: 125 * scale, y: 110 * scale)
                    )
                    path.addCurve(
                        to: CGPoint(x: 140 * scale, y: 110 * scale),
                        control1: CGPoint(x: 135 * scale, y: 130 * scale),
                        control2: CGPoint(x: 140 * scale, y: 110 * scale)
                    )
                }
                .stroke(
                    Color.white,
                    style: StrokeStyle(lineWidth: 6 * scale, lineCap: .round, lineJoin: .round)
                )
                .shadow(color: .blue.opacity(0.3), radius: 4 * scale)
            }
            .frame(width: w, height: h)
        }
        .frame(width: size, height: size)
    }
}

#Preview {
    VStack {
        LectioLogoView(size: 100)
        LectioLogoView(size: 44)
    }
    .padding()
    .background(Color.black)
}
