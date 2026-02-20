import SwiftUI
import SwiftData

struct QuotePreviewSheet: View {
    let quote: String
    let bookTitle: String
    let bookAuthor: String
    let coverImage: UIImage?
    let onDismiss: () -> Void
    var existingQuote: SDSavedQuote? = nil
    
    @State private var generatedImage: UIImage?
    @State private var isGenerating = false
    @State private var showShareSheet = false
    @State private var selectedTheme: QuoteCardView.QuoteCardTheme = .editorial
    @Environment(\.modelContext) private var modelContext
    @State private var isSaved = false
    
    // Editing State
    @State private var isEditingText = false
    @State private var editableQuote: String = ""
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                // Interactive Preview (scaled down)
                GeometryReader { geo in
                    let scale = min(geo.size.width / 375, geo.size.height / (375 * (16/9))) * 0.9
                    
                    ZStack {
                        QuoteCardView(
                            quote: editableQuote.isEmpty ? quote : editableQuote,
                            author: bookAuthor,
                            title: bookTitle,
                            coverImage: coverImage,
                            theme: selectedTheme
                        )
                        .scaleEffect(scale)
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
                .layoutPriority(1)
                
                // Theme Selector
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(QuoteCardView.QuoteCardTheme.allCases) { theme in
                            Button {
                                withAnimation { selectedTheme = theme }
                                generateImage()
                            } label: {
                                Text(theme.rawValue)
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(selectedTheme == theme ? Color.blue : Color.gray.opacity(0.1))
                                    .foregroundColor(selectedTheme == theme ? .white : .primary)
                                    .cornerRadius(20)
                            }
                        }
                    }
                    .padding(.horizontal)
                }
                
                // Actions
                HStack(spacing: 12) {
                    // Edit Button
                    Button {
                        if editableQuote.isEmpty { editableQuote = quote }
                        isEditingText = true
                    } label: {
                        Image(systemName: "pencil")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(width: 50, height: 50)
                            .background(Color.gray.opacity(0.3))
                            .cornerRadius(12)
                    }

                    // Share Button
                    if let image = generatedImage {
                        Button {
                            showShareSheet = true
                        } label: {
                            Label("Поделиться", systemImage: "square.and.arrow.up")
                                .font(.headline)
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(Color.blue)
                                .cornerRadius(12)
                        }
                    } else {
                        Button {
                            generateImage()
                        } label: {
                            HStack {
                                if isGenerating {
                                    ProgressView().tint(.white)
                                }
                                Text("Обновить")
                            }
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(Color.blue)
                            .cornerRadius(12)
                        }
                        .disabled(isGenerating)
                    }
                    
                    // Save Button
                    Button {
                        saveToDiary()
                    } label: {
                        Image(systemName: isSaved ? "checkmark.circle.fill" : "bookmark")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(width: 50, height: 50)
                            .background(isSaved ? Color.green : Color.blue.opacity(0.8))
                            .cornerRadius(12)
                    }
                    .disabled(isSaved)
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
            .sheet(isPresented: $isEditingText) {
                NavigationStack {
                    Form {
                        Section("Текст цитаты") {
                            TextEditor(text: $editableQuote)
                                .frame(minHeight: 150)
                        }
                    }
                    .navigationTitle("Редактировать")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Готово") {
                                isEditingText = false
                                generateImage()
                            }
                        }
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Отмена") {
                                isEditingText = false
                            }
                        }
                    }
                }
                .presentationDetents([.medium])
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .bold)) // Standard close size
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .onAppear {
                if editableQuote.isEmpty { editableQuote = quote }
                if let existing = existingQuote {
                    if let existingTheme = QuoteCardView.QuoteCardTheme(rawValue: existing.themeRaw) {
                        selectedTheme = existingTheme
                    }
                }
                // Delay to allow layout
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    generateImage()
                }
            }
            .onChange(of: selectedTheme) { _, _ in
                // Debounced generation could go here if needed
            }
        }
    }
    
    @MainActor
    private func generateImage() {
        isGenerating = true
        
        let targetQuote = editableQuote.isEmpty ? quote : editableQuote
        
        // Render view to image
        let renderer = ImageRenderer(content: 
            QuoteCardView(
                quote: targetQuote,
                author: bookAuthor,
                title: bookTitle,
                coverImage: coverImage,
                theme: selectedTheme
            )
            .frame(width: 375, height: 375 * (16/9))
        )
        
        renderer.scale = UIScreen.main.scale
        
        if let image = renderer.uiImage {
            self.generatedImage = image
        }
        
        isGenerating = false
    }
    
    private func saveToDiary() {
        let textToSave = editableQuote.isEmpty ? quote : editableQuote
        
        if let existing = existingQuote {
            existing.text = textToSave
            existing.themeRaw = selectedTheme.rawValue
            // Date is intentionally left to its original creation date or we could update it.
            // Keeping original date is usually expected for diaries.
        } else {
            let newQuote = SDSavedQuote(
                bookId: UUID(), // Fallback or search if needed
                bookTitle: bookTitle,
                author: bookAuthor,
                text: textToSave,
                themeRaw: selectedTheme.rawValue
            )
            modelContext.insert(newQuote)
        }
        
        withAnimation {
            isSaved = true
        }
        Haptics.success()
    }
}
