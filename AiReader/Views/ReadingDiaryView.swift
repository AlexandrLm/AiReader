import SwiftUI
import SwiftData

@MainActor
struct ReadingDiaryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: Int = 0
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Custom Header
                    VStack(spacing: 20) {
                        HStack {
                            Button {
                                dismiss()
                            } label: {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(.primary)
                                    .padding(8)
                                    .background(Color.primary.opacity(0.05))
                                    .clipShape(Circle())
                            }
                            
                            Spacer()
                            
                            Text("Дневник читателя")
                                .font(.system(.headline, design: .rounded))
                                .fontWeight(.bold)
                            
                            Spacer()
                            
                            // Placeholder for balance
                            Circle()
                                .fill(.clear)
                                .frame(width: 34, height: 34)
                        }
                        .padding(.horizontal)
                        
                        // Custom Tab Switcher
                        HStack(spacing: 0) {
                            ForEach(["Летопись", "Цитаты"].indices, id: \.self) { index in
                                Button {
                                    withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                                        selectedTab = index
                                    }
                                } label: {
                                    Text(["Летопись", "Цитаты"][index])
                                        .font(.system(.subheadline, design: .rounded))
                                        .fontWeight(selectedTab == index ? .bold : .medium)
                                        .padding(.vertical, 8)
                                        .frame(maxWidth: .infinity)
                                        .background {
                                            if selectedTab == index {
                                                Capsule()
                                                    .fill(Color.primary)
                                                    .matchedGeometryEffect(id: "tab", in: tabNamespace)
                                            }
                                        }
                                        .foregroundStyle(selectedTab == index ? (Color(uiColor: .systemBackground)) : .secondary)
                                }
                                .buttonStyle(ScaleButtonStyle())
                            }
                        }
                        .padding(4)
                        .background(Color.primary.opacity(0.05))
                        .clipShape(Capsule())
                        .padding(.horizontal, 32)
                        .padding(.bottom, 12)
                    }
                    .padding(.top, 8)
                    .background(
                        Rectangle()
                            .fill(.ultraThinMaterial)
                            .overlay(alignment: .top) {
                                // Subtle glow
                                Ellipse()
                                    .fill(Color.blue.opacity(0.1))
                                    .frame(width: 200, height: 100)
                                    .offset(y: -50)
                                    .blur(radius: 50)
                            }
                            .ignoresSafeArea(edges: .top)
                    )
                    
                    if selectedTab == 0 {
                        ReadingChronicleView()
                            .transition(.move(edge: .leading).combined(with: .opacity))
                    } else {
                        QuotesLibraryView()
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
            }
            .navigationBarHidden(true)
        }
    }
    
    @Namespace private var tabNamespace
}

#Preview {
    ReadingDiaryView()
}
