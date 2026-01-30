import SwiftUI

struct QuoteCardView: View {
    let quote: String
    let author: String
    let title: String
    let coverImage: UIImage?
    
    // Aesthetic settings (could be configurable later)
    private let fontName = "New York"
    private let cardAspectRatio: CGFloat = 9/16 // For Stories
    
    var body: some View {
        ZStack {
            // Background Layer
            if let cover = coverImage {
                GeometryReader { geo in
                    Image(uiImage: cover)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .blur(radius: 45) // Smoother blur
                        .overlay(Color.black.opacity(0.6)) // Darker for better text pop
                        .clipped()
                }
            } else {
                LinearGradient(
                    colors: [Color(hex: "0F2027"), Color(hex: "203A43"), Color(hex: "2C5364")],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            
            // Texture / Noise (Simulated with high contrast overlay)
            Rectangle()
                .fill(.white.opacity(0.02))
                .blendMode(.overlay)
            
            // Content Layer
            VStack(spacing: 0) {
                
                // Header
                HStack {
                    Image(systemName: "quote.opening")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.white.opacity(0.6))
                    Spacer()
                    RuneLogoView(size: 28)
                        .opacity(0.8)
                }
                .padding(.horizontal, 32)
                .padding(.top, 48)
                
                Spacer()
                
                // Quote Text
                Text(quote)
                    .font(.custom("Didot", size: 42)) // Premium Serif
                    .fontWeight(.bold) // Didot Bold is very stylish
                    .multilineTextAlignment(.leading)
                    .lineSpacing(6)
                    .foregroundColor(.white)
                    .padding(.horizontal, 32)
                    .shadow(color: .black.opacity(0.6), radius: 6, x: 0, y: 3)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                // Decorative Line
                Rectangle()
                    .fill(Color.white.opacity(0.4))
                    .frame(height: 2)
                    .frame(width: 60)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 32)
                    .padding(.bottom, 24)
                    .padding(.horizontal, 32)
                
                // Author
                Text(author.uppercased())
                    .font(.custom("AvenirNext-Bold", size: 14)) // Geometric contrast
                    .tracking(2)
                    .foregroundColor(.white.opacity(0.9))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 32)
                    
                Spacer()
                
                // Book Info Footer (Minimal)
                HStack(spacing: 16) {
                    if let cover = coverImage {
                        Image(uiImage: cover)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 40, height: 60)
                            .cornerRadius(4)
                            .shadow(radius: 5)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(.white.opacity(0.2), lineWidth: 1)
                            )
                    }
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white.opacity(0.7))
                            .lineLimit(1)
                            
                        Text("Rune Reader")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white.opacity(0.4))
                            .textCase(.uppercase)
                    }
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 40)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: 375, height: 375 * (16/9)) // Standard width x aspect ratio
        .background(Color.black)
        .drawingGroup()
    }
}


