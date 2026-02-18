import SwiftUI

// MARK: - BookCard (List Style)

struct BookCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let book: Book
    var showContinueBadge: Bool = false
    
    var body: some View {
        HStack(spacing: 0) {
            BookCoverView(book: book, size: CGSize(width: 96, height: 144))
            
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(book.title)
                            .font(.system(.headline, design: .rounded))
                            .fontWeight(.bold)
                            .foregroundColor(.primary)
                            .lineLimit(2)
                        
                        Text(book.author)
                            .font(.system(.subheadline, design: .rounded))
                            .fontWeight(.medium)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    
                    Spacer(minLength: 4)
                    
                    Spacer(minLength: 4)
                    
                    if book.progress > 0 || showContinueBadge {
                        progressSection
                    }
                }
                .padding(.vertical, 12)
                
                if !showContinueBadge {
                    Spacer()
                    
                    if book.isFinished {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.subheadline)
                            .foregroundStyle(.blue)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.primary.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    Color.primary.opacity(0.06),
                    lineWidth: 1
                )
        )
        .shadow(
            color: .clear,
            radius: 12, x: 0, y: 6
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
    
    private var progressSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(Int(book.progress * 100))%")
                    .font(.system(.caption2, design: .rounded))
                    .fontWeight(.bold)
                    .foregroundColor(.primary)
                
                Spacer()
                
                if showContinueBadge {
                    HStack(spacing: 4) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 8, weight: .bold))
                        Text("Продолжить")
                            .font(.system(size: 9, weight: .black))
                    }
                    .foregroundColor(.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.1))
                    .clipShape(Capsule())
                }
            }
            
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.1))
                    
                    Capsule()
                        .fill(Color.primary)
                        .frame(width: geo.size.width * book.progress)
                }
            }
            .frame(height: 3)
        }
    }
}

// MARK: - BookListItem

struct BookListItem: View {
    let book: Book
    var showContinueBadge: Bool = false
    
    var body: some View {
        BookCard(book: book, showContinueBadge: showContinueBadge)
    }
}

// MARK: - BookGridItem

struct BookGridItem: View {
    let book: Book
    var showContinueBadge: Bool = false
    
    var body: some View {
        BookGridCard(book: book, showContinueBadge: showContinueBadge)
    }
}

// MARK: - BookGridCard

struct BookGridCard: View {
    let book: Book
    var showContinueBadge: Bool = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            BookCoverView(book: book, size: CGSize(width: (UIScreen.main.bounds.width - 48) / 2, height: ((UIScreen.main.bounds.width - 48) / 2) * 1.5))
                .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(book.title)
                    .font(.system(.subheadline, design: .rounded))
                    .fontWeight(.bold)
                    .foregroundColor(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                
                Text(book.author)
                    .font(.system(.caption, design: .rounded))
                    .fontWeight(.medium)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 4)
            
            if book.progress > 0 || showContinueBadge {
                gridProgressSection
                    .padding(.horizontal, 4)
            }
        }
        .padding(.bottom, 8)
    }
    
    private var gridProgressSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.1))
                    
                    Capsule()
                        .fill(Color.primary)
                        .frame(width: geo.size.width * book.progress)
                }
            }
            .frame(height: 2)
            
            if showContinueBadge {
                Text("\(Int(book.progress * 100))%")
                    .font(.system(size: 8, weight: .bold, design: .rounded))
                    .foregroundColor(.secondary)
            }
        }
    }
}

// MARK: - BookCoverView

struct BookCoverView: View {
    let book: Book
    let size: CGSize
    @EnvironmentObject private var bookManager: BookManager
    @State private var coverImage: UIImage?
    
    var body: some View {
        ZStack {
            if let image = coverImage {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .clipped()
            } else {
                FallbackCoverView(book: book, size: size)
            }
            
            coverOverlay
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .task(id: book) {
            coverImage = bookManager.loadCover(for: book)
        }
    }
    
    private var coverOverlay: some View {
        ZStack {
            // Glare effect (Top highlight only)
            LinearGradient(
                colors: [.white.opacity(0.15), .clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .blendMode(.overlay)
        }
    }
}

// MARK: - FallbackCoverView

struct FallbackCoverView: View {
    let book: Book
    let size: CGSize
    
    private var palette: (primary: Color, secondary: Color, accent: Color) {
        CoverGradient.getPalette(for: book)
    }
    
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [palette.primary, palette.secondary],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            
            decorativeCircles
            titleContent
        }
    }
    
    private var decorativeCircles: some View {
        ZStack {
            Circle()
                .fill(palette.accent.opacity(0.15))
                .frame(width: size.width * 0.8)
                .offset(x: size.width * 0.3, y: -size.height * 0.2)
                .blur(radius: 20)
            
            Circle()
                .fill(palette.primary.opacity(0.2))
                .frame(width: size.width * 0.6)
                .offset(x: -size.width * 0.2, y: size.height * 0.3)
                .blur(radius: 15)
        }
    }
    
    private var titleContent: some View {
        VStack(spacing: 8) {
            Spacer()
            
            decorativeLine
            
            Text(book.title.prefix(1).uppercased())
                .font(.system(size: size.width * 0.35, weight: .bold, design: .serif))
                .foregroundStyle(
                    .linearGradient(
                        colors: [.white.opacity(0.9), .white.opacity(0.6)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            
            decorativeLine
            
            Spacer()
            
            Text(book.author.prefix(1).uppercased())
                .font(.system(size: size.width * 0.12, weight: .medium, design: .serif))
                .foregroundColor(.white.opacity(0.5))
                .padding(.bottom, 12)
        }
    }
    
    private var decorativeLine: some View {
        RoundedRectangle(cornerRadius: 1)
            .fill(.white.opacity(0.3))
            .frame(width: size.width * 0.4, height: 2)
    }
}

// MARK: - ScaleButtonStyle

struct ScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}
