import SwiftUI

struct GlossaryPopupOverlay: View {
    let term: String
    let translation: String
    let theme: ReaderTheme
    let onClose: () -> Void
    
    var body: some View {
        ZStack {
            // Semi-transparent background for tapping out
            Color.black.opacity(0.1)
                .ignoresSafeArea()
                .onTapGesture { onClose() }
            
            VStack {
                Spacer()
                
                VStack(spacing: 16) {
                    // Handle
                    Capsule()
                        .fill(theme.textColor.opacity(0.1))
                        .frame(width: 36, height: 5)
                        .padding(.top, 8)
                    
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(term)
                                .font(.headline)
                                .foregroundStyle(theme.textColor)
                            
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.right")
                                    .font(.caption)
                                    .foregroundStyle(theme.secondaryTextColor)
                                
                                Text(translation)
                                    .font(.title3)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(theme.tintColor)
                            }
                        }
                        
                        Spacer()
                        
                        Button(action: onClose) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 24))
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(theme.secondaryTextColor)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 20)
                }
                .background {
                    RoundedRectangle(cornerRadius: 24)
                        .fill(theme.backgroundColor)
                        .shadow(color: .black.opacity(0.1), radius: 20, y: -10)
                }
                .padding(.horizontal)
                .padding(.bottom, 40) // Above safe area/navigation
            }
        }
    }
}
