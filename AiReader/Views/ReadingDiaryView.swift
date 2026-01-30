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
                    // Custom Header with Picker
                    VStack(spacing: 16) {
                        HStack {
                            Button {
                                dismiss()
                            } label: {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(.primary)
                            }
                            
                            Spacer()
                            
                            Text("Дневник читателя")
                                .font(.headline)
                                .fontWeight(.bold)
                            
                            Spacer()
                            
                            // Invisible button for centering
                            Image(systemName: "chevron.left")
                                .opacity(0)
                        }
                        .padding(.horizontal)
                        
                        Picker("Раздел", selection: $selectedTab) {
                            Text("Летопись").tag(0)
                            Text("Цитаты").tag(1)
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal)
                        .padding(.bottom, 8)
                    }
                    .padding(.top, 8)
                    .background(
                        Rectangle()
                            .fill(.ultraThinMaterial)
                            .ignoresSafeArea(edges: .top)
                    )
                    
                    if selectedTab == 0 {
                        ReadingChronicleView()
                    } else {
                        QuotesLibraryView()
                    }
                }
            }
            .navigationBarHidden(true)
        }
    }
}

#Preview {
    ReadingDiaryView()
}
