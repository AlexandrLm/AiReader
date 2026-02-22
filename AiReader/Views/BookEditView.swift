import SwiftUI
import PhotosUI
import os

struct BookEditView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var bookManager: BookManager
    
    let book: Book
    
    @State private var title: String
    @State private var author: String
    @State private var selectedItem: PhotosPickerItem?
    @State private var selectedImage: UIImage?
    @State private var isSaving = false
    
    init(book: Book) {
        self.book = book
        _title = State(initialValue: book.title)
        _author = State(initialValue: book.author)
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Обложка") {
                    HStack {
                        Spacer()
                        VStack(spacing: 12) {
                            if let image = selectedImage {
                                Image(uiImage: image)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 120, height: 180)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .shadow(radius: 5)
                            } else {
                                BookCoverView(book: book, size: CGSize(width: 120, height: 180))
                                    .shadow(radius: 5)
                            }
                            
                            PhotosPicker(selection: $selectedItem, matching: .images) {
                                Label("Выбрать фото", systemImage: "photo")
                                    .font(.subheadline)
                            }
                        }
                        Spacer()
                    }
                    .padding(.vertical, 8)
                }
                
                Section("Информация") {
                    TextField("Название", text: $title)
                    TextField("Автор", text: $author)
                }
            }
            .navigationTitle("Редактирование")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        saveChanges()
                    }
                    .disabled(title.isEmpty || isSaving)
                }
            }
            .onChange(of: selectedItem) { _, newItem in
                Task {
                    do {
                        if let data = try await newItem?.loadTransferable(type: Data.self),
                           let image = UIImage(data: data) {
                            selectedImage = image
                        }
                    } catch {
                        Log.error("Failed to load image from PhotosPicker: \(error.localizedDescription)")
                    }
                }
            }
            .overlay {
                if isSaving {
                    ProgressView()
                        .padding()
                        .background(.ultraThinMaterial)
                        .cornerRadius(10)
                }
            }
        }
    }
    
    private func saveChanges() {
        isSaving = true
        Task {
            if title != book.title || author != book.author {
                await bookManager.updateMetadata(for: book, title: title, author: author)
            }
            
            if let image = selectedImage {
                await bookManager.updateCover(for: book, image: image)
            }
            
            isSaving = false
            dismiss()
        }
    }
}
