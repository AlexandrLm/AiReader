import SwiftUI

@MainActor
struct ReaderOverlayModifiers: ViewModifier {
    var viewModel: ReaderViewModel
    @Bindable var translationManager: TranslationManager
    
    let book: Book
    
    @Binding var showSearch: Bool
    @Binding var selectedTextOriginal: String
    @Binding var selectedTextTranslation: String
    @Binding var showTranslationResult: Bool
    @Binding var isTranslatingSelection: Bool
    @Binding var showOutOfQuotaOverlay: Bool
    @Binding var showFootnotePopup: Bool
    @Binding var selectedFootnoteText: String
    @Binding var showGlossaryAddAlert: Bool
    @Binding var glossaryTermToAdd: String
    @Binding var glossaryTranslationInput: String
    @Binding var showQuotePreview: Bool
    @Binding var selectedQuoteText: String
    
    let theme: ReaderTheme
    let showRewardedAd: () -> Void
    
    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .showRewardedAd)) { _ in
                showRewardedAd()
            }
            .sheet(isPresented: $showSearch) {
                SearchView(
                    viewModel: viewModel,
                    theme: theme,
                    onDismiss: { showSearch = false }
                )
            }
            .sheet(isPresented: $showTranslationResult) {
                TranslationResultView(
                    originalText: selectedTextOriginal,
                    translation: selectedTextTranslation,
                    onClose: { showTranslationResult = false }
                )
            }
            .sheet(isPresented: $showFootnotePopup) {
                FootnotePopupView(
                    text: selectedFootnoteText,
                    onClose: { showFootnotePopup = false }
                )
                .presentationDetents([.medium, .fraction(0.3)])
                .presentationDragIndicator(.visible)
            }
            .alert("Добавить в глоссарий", isPresented: $showGlossaryAddAlert) {
                TextField("Перевод", text: $glossaryTranslationInput)
                Button("Отмена", role: .cancel) { }
                Button("Сохранить") {
                    if !glossaryTermToAdd.isEmpty && !glossaryTranslationInput.isEmpty {
                        translationManager.addGlossaryTerm(term: glossaryTermToAdd, translation: glossaryTranslationInput)
                        Haptics.success()
                    }
                }
            } message: {
                Text("Введите правильный перевод для «\(glossaryTermToAdd)»")
            }
            .overlay {
                if isTranslatingSelection {
                    ZStack {
                        Color.black.opacity(0.3).ignoresSafeArea()
                        VStack(spacing: 16) {
                            ProgressView()
                                .scaleEffect(1.5)
                                .tint(.white)
                            Text("Переводим...")
                                .font(.headline)
                                .foregroundColor(.white)
                        }
                        .padding(30)
                        .background(Color.black.opacity(0.7))
                        .cornerRadius(20)
                    }
                    .transition(.opacity)
                }
                if showOutOfQuotaOverlay {
                    QuotaExhaustedOverlay(
                        isPresented: $showOutOfQuotaOverlay,
                        onWatchAd: showRewardedAd,
                        onGetPro: { translationManager.showAccessRequired = true },
                        theme: theme
                    )
                    .transition(.opacity)
                }
            }
            .sheet(isPresented: $showQuotePreview) {
                if !selectedQuoteText.isEmpty {
                    QuotePreviewSheet(
                        quote: selectedQuoteText,
                        bookTitle: book.title,
                        bookAuthor: book.author,
                        coverImage: UIImage(contentsOfFile: book.coverUrl.path),
                        onDismiss: { showQuotePreview = false }
                    )
                }
            }
    }
}
