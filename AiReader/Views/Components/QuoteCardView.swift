import SwiftUI

struct QuoteCardView: View {
    let quote: String
    let author: String
    let title: String
    let coverImage: UIImage?
    
    let theme: QuoteCardTheme
    
    // MARK: - Themes
    enum QuoteCardTheme: String, CaseIterable, Identifiable {
        case editorial = "Editorial"
        case minimal = "Minimal"
        case bold = "Bold"
        
        var id: String { rawValue }
    }
    
    var body: some View {
        ZStack {
            // Background Layer
            if let cover = coverImage {
                GeometryReader { geo in
                    Image(uiImage: cover)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .blur(radius: theme == .minimal ? 20 : 45) // Less blur for minimal
                        .overlay(Color.black.opacity(theme == .minimal ? 0.3 : 0.6)) 
                        .clipped()
                }
            } else {
                LinearGradient(
                    colors: [Color(hex: "0F2027"), Color(hex: "203A43"), Color(hex: "2C5364")],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            
            // Texture / Noise (Only for Editorial)
            if theme == .editorial {
                Rectangle()
                    .fill(.white.opacity(0.02))
                    .blendMode(.overlay)
            }
            
            // Vignette (Editorial & Bold)
            if theme != .minimal {
                RadialGradient(
                    gradient: Gradient(colors: [.clear, .black.opacity(0.8)]),
                    center: .center,
                    startRadius: 200,
                    endRadius: 600
                )
                .blendMode(.multiply)
            }
            
            // Content Layer
            VStack(spacing: 0) {
                
                if theme == .editorial {
                    editorialHeader
                    Spacer()
                    editorialContent
                    Spacer()
                    editorialFooter
                } else if theme == .minimal {
                    Spacer()
                    minimalContent
                    Spacer()
                    minimalFooter
                } else {
                    Spacer()
                    boldContent
                    Spacer()
                    boldFooter
                }
            }
        }
        .frame(width: 375, height: 375 * (16/9)) // Standard width x aspect ratio
        .background(Color.black)
        .drawingGroup()
    }
    
    // MARK: - Editorial Style
    private var editorialHeader: some View {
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
    }
    
    private var editorialContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(quote)
                .font(.custom("Didot", size: 42))
                .fontWeight(.bold)
                .multilineTextAlignment(.leading)
                .lineSpacing(6)
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.6), radius: 6, x: 0, y: 3)
                .minimumScaleFactor(0.5)
            
            Rectangle()
                .fill(Color.white.opacity(0.4))
                .frame(height: 2)
                .frame(width: 60)
                .padding(.top, 32)
                .padding(.bottom, 24)
            
            Text(author.uppercased())
                .font(.custom("AvenirNext-Bold", size: 14))
                .tracking(2)
                .foregroundColor(.white.opacity(0.9))
        }
        .padding(.horizontal, 32)
    }
    
    private var editorialFooter: some View {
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
    
    // MARK: - Minimal Style
    private var minimalContent: some View {
        VStack(spacing: 24) {
             Image(systemName: "quote.opening")
                .font(.system(size: 32))
                .foregroundColor(.white.opacity(0.8))
            
            Text(quote)
                .font(.system(size: 32, weight: .medium, design: .default))
                .multilineTextAlignment(.center)
                .lineSpacing(8)
                .foregroundColor(.white)
                .minimumScaleFactor(0.5)
            
            Text("— \(author)")
                .font(.system(size: 16, weight: .regular, design: .monospaced))
                .foregroundColor(.white.opacity(0.7))
        }
        .padding(.horizontal, 40)
    }
    
    private var minimalFooter: some View {
        HStack {
            RuneLogoView(size: 24).opacity(0.7)
            Text(title)
                .font(.caption)
                .foregroundColor(.white.opacity(0.5))
        }
        .padding(.bottom, 40)
    }
    
    // MARK: - Bold Style
    private var boldContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(quote.uppercased())
                .font(.system(size: 48, weight: .black, design: .rounded))
                .multilineTextAlignment(.leading)
                .lineSpacing(0)
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.5), radius: 0, x: 2, y: 2) // Retro shadow
                .minimumScaleFactor(0.5)
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    private var boldFooter: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(author)
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.yellow) // Pop color
            
            HStack {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white.opacity(0.8))
                Spacer()
                RuneLogoView(size: 32)
            }
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 48)
    }
}


