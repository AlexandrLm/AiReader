import SwiftUI

struct QuotaExhaustedOverlay: View {
    @Binding var isPresented: Bool
    var onWatchAd: () -> Void
    var onGetPro: () -> Void
    var theme: ReaderTheme
    
    var body: some View {
        ZStack {
            // Background blur
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()
            
            VStack(spacing: 24) {
                Image(systemName: "sparkles")
                    .font(.system(size: 40, weight: .light))
                    .foregroundColor(theme.textColor)
                
                VStack(spacing: 12) {
                    Text("AI-квота исчерпана")
                        .font(.title2.weight(.bold))
                        .foregroundColor(theme.textColor)
                        .multilineTextAlignment(.center)
                    
                    Text("Мы используем передовые языковые модели для сохранения стиля автора. Вычислительные мощности требуют затрат.")
                        .font(.subheadline)
                        .foregroundColor(theme.textColor.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                }
                
                VStack(spacing: 16) {
                    Button {
                        isPresented = false
                        onWatchAd()
                    } label: {
                        HStack {
                            Image(systemName: "play.fill")
                            Text("Продолжить чтение (~10 страниц) за рекламу")
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(12)
                    }
                    
                    Button {
                        isPresented = false
                        onGetPro()
                    } label: {
                        HStack {
                            Image(systemName: "infinity")
                            Text("Получить безлимит с Rune Pro")
                                .font(.subheadline.weight(.bold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(
                            LinearGradient(colors: [.purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                        .foregroundColor(.white)
                        .cornerRadius(12)
                    }
                }
                .padding(.horizontal, 30)
                
                Button("Отмена") {
                    isPresented = false
                }
                .font(.footnote)
                .foregroundColor(theme.textColor.opacity(0.6))
                .padding(.top, 8)
            }
            .padding(.vertical, 40)
            .background(Color(theme.backgroundColor).opacity(0.8))
            .cornerRadius(24)
            .padding(20)
            .shadow(color: Color.black.opacity(0.2), radius: 20, y: 10)
        }
    }
}
