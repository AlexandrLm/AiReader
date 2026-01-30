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
                Image(uiImage: cover)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .blur(radius: 40)
                    .overlay(Color.black.opacity(0.4)) // Darken for readability
                    .clipped()
            } else {
                LinearGradient(
                    colors: [Color(hex: "232526"), Color(hex: "414345")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            
            // Content Layer
            VStack(spacing: 0) {
                Spacer()
                
                // Quote Icon
                Image(systemName: "quote.opening")
                    .font(.system(size: 44))
                    .foregroundColor(.white.opacity(0.8))
                    .padding(.bottom, 24)
                
                // Quote Text
                Text(quote)
                    .font(.custom("New York", size: 28)) // Fallback to system serif if not available
                    .italic()
                    .fontWeight(.medium)
                    .multilineTextAlignment(.center)
                    .lineSpacing(8)
                    .foregroundColor(.white)
                    .padding(.horizontal, 32)
                    .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)
                    .minimumScaleFactor(0.5) // Auto-scale down if text is long
                
                Spacer()
                
                // Book Info Footer
                HStack(spacing: 16) {
                    // Small Cover
                    if let cover = coverImage {
                        Image(uiImage: cover)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 48, height: 72) // 2:3 ratio
                            .cornerRadius(6)
                            .shadow(radius: 4)
                    } else {
                        // Fallback cover placeholder
                        Rectangle()
                            .fill(Color.gray.opacity(0.3))
                            .frame(width: 48, height: 72)
                            .cornerRadius(6)
                            .overlay {
                                Image(systemName: "book.closed")
                                    .foregroundColor(.white)
                            }
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title)
                            .font(.system(size: 16, weight: .semibold, design: .serif))
                            .foregroundColor(.white)
                            .lineLimit(2)
                        
                        Text(author)
                            .font(.system(size: 14, weight: .regular, design: .default))
                            .foregroundColor(.white.opacity(0.8))
                            .lineLimit(1)
                    }
                    
                    Spacer()
                    
                    // Rune Logo
                    RuneLogoView(size: 32)
                        .opacity(0.9)
                }
                .padding(20)
                .background(.ultraThinMaterial) // Glassmorphism
                .cornerRadius(16)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.white.opacity(0.2), lineWidth: 0.5)
                )
                .padding(.horizontal, 24)
                .padding(.bottom, 48)
            }
        }
        .frame(width: 375, height: 375 * (16/9)) // Standard width x aspect ratio
        .background(Color.black) // Fallback background
        .drawingGroup() // Helps with rendering complex view hierarchies
    }
}


