import SwiftUI

struct RuneLogoView: View {
    var size: CGFloat = 44
    
    var body: some View {
        Image("AppLogo")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)
    }
}

#Preview {
    VStack {
        RuneLogoView(size: 100)
        RuneLogoView(size: 44)
    }
    .padding()
    .background(Color.white)
}
