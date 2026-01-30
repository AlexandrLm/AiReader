import SwiftUI

struct QuotePreviewSheet: View {
    let quote: String
    let bookTitle: String
    let bookAuthor: String
    let coverImage: UIImage?
    let onDismiss: () -> Void
    
    @State private var generatedImage: UIImage?
    @State private var isGenerating = false
    @State private var showShareSheet = false
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Spacer()
                
                // Interactive Preview (scaled down)
                GeometryReader { geo in
                    let scale = min(geo.size.width / 375, geo.size.height / (375 * (16/9))) * 0.9
                    
                    ZStack {
                        QuoteCardView(
                            quote: quote,
                            author: bookAuthor,
                            title: bookTitle,
                            coverImage: coverImage
                        )
                        .scaleEffect(scale)
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
                
                Spacer()
                
                // Actions
                HStack(spacing: 16) {
                    if let image = generatedImage {
                        Button {
                            showShareSheet = true
                        } label: {
                            Label("Поделиться изображением", systemImage: "square.and.arrow.up")
                                .font(.headline)
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.blue)
                                .cornerRadius(12)
                        }
                    } else {
                        Button {
                            generateImage()
                        } label: {
                            HStack {
                                if isGenerating {
                                    ProgressView()
                                        .tint(.white)
                                        .padding(.trailing, 8)
                                }
                                Text(isGenerating ? "Создание..." : "Подготовить")
                            }
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.blue)
                            .cornerRadius(12)
                        }
                        .disabled(isGenerating)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom)
            }
            .background(Color(UIColor.systemGroupedBackground))
            .navigationTitle("Создание цитаты")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showShareSheet) {
                if let image = generatedImage {
                    ActivityViewController(activityItems: [image])
                        .presentationDetents([.medium, .large])
                }
            }
            .navigationTitle("Создание цитаты")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") {
                        onDismiss()
                    }
                }
            }
            .onAppear {
                // Auto-generate on appear after a slight delay to ensure layout
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    generateImage()
                }
            }
        }
    }
    
    @MainActor
    private func generateImage() {
        isGenerating = true
        
        // Render view to image
        let renderer = ImageRenderer(content: 
            QuoteCardView(
                quote: quote,
                author: bookAuthor,
                title: bookTitle,
                coverImage: coverImage
            )
            // Ensure exact size for renderer
            .frame(width: 375, height: 375 * (16/9))
        )
        
        renderer.scale = UIScreen.main.scale // High resolution
        
        if let image = renderer.uiImage {
            self.generatedImage = image
        }
        
        isGenerating = false
    }
}
