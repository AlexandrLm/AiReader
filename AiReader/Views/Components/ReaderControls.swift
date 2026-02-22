import SwiftUI

struct ReaderControls: View {
    @ObservedObject var viewModel: ReaderViewModel
    @ObservedObject var translationManager: TranslationManager
    var theme: ReaderTheme
    var themeName: String
    var isPagedMode: Bool
    var onDismiss: () -> Void
    var onShowSearch: () -> Void // New callback
    
    @EnvironmentObject var energyManager: TranslationEnergyManager
    
    @State private var showProgressSlider = false
    @State private var sliderProgress: Double = 0.0
    @State private var isDraggingSlider = false
    
    // Average reading speed (words per minute)
    private let wordsPerMinute = 200
    
    var body: some View {
        ZStack {
            if viewModel.showControls {
                VStack {
                    topBar
                        .transition(.move(edge: .top).combined(with: .opacity))
                    Spacer()
                    bottomBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: viewModel.showControls)
        .environment(\.colorScheme, theme.colorScheme)
        .onAppear {
            sliderProgress = calculateProgress()
        }
        .onChange(of: viewModel.currentVisibleIndex) { _, _ in
            if !isDraggingSlider {
                sliderProgress = calculateProgress()
            }
        }
        .onChange(of: viewModel.currentPageIndex) { _, _ in
            if !isDraggingSlider {
                sliderProgress = calculateProgress()
            }
        }
    }
    
    private var topBar: some View {
        VStack(spacing: 8) {
            // Energy Bar (only for free users)
            if !RevenueCatSubscriptionManager.shared.isPro {
                if energyManager.shouldShowEnergyBar {
                    EnergyBarView(onWatchAd: {
                        // Handle ad presentation logic here or via callback
                        // Since ReaderControls doesn't have direct access to showRewardedAd, 
                        // we might need to rely on the parent or notifications, 
                        // but for now let's use the existing flow or a new callback if needed.
                        // However, EnergyBarView handles the tap mostly internally or via callback.
                        // We will need to inject the ad showing logic.
                        // IMPORTANT: The original ReaderView had a closure for onWatchAd. 
                        // We should probably add that to ReaderControls or use a notification.
                        // For now, let's look at how EnergyBarView was used in ReaderView.
                        // It used `showRewardedAd`. We need to pass that down.
                        NotificationCenter.default.post(name: .showRewardedAd, object: nil)
                    })
                    .padding(.horizontal)
                }
            }
            
            HStack {
                Button(action: onDismiss) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(theme.textColor)
                        .frame(width: 44, height: 44)
                }
                .liquidGlass(cornerRadius: 22, highlightOpacity: 0.3)
                
                Spacer()
                
                // Search Button
                Button(action: {
                    Haptics.light()
                    onShowSearch()
                }) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(theme.textColor)
                        .frame(width: 44, height: 44)
                }
                .liquidGlass(cornerRadius: 22, highlightOpacity: 0.3)
            }
            .padding(.horizontal)
        }
        .padding(.top, 8) // Small top padding, relying on safe area
    }
    
    private var bottomBar: some View {
        VStack(spacing: 12) {
            if showProgressSlider {
                progressSliderView
                    .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.95)))
            }
            
            VStack(spacing: 12) {
                // Thin progress line above the capsule
                GeometryReader { geo in
                    Rectangle()
                        .fill(theme.textColor.opacity(0.15))
                        .overlay(
                            Rectangle()
                                .fill(theme.textColor.opacity(0.8))
                                .frame(width: max(0, geo.size.width * CGFloat(calculateProgress()))),
                            alignment: .leading
                        )
                }
                .frame(height: 2)
                .cornerRadius(1)
                .padding(.horizontal, 32)
                
                HStack(spacing: 16) {
                    controlButton(icon: "list.bullet", action: { viewModel.showTOC.toggle() })
                        .accessibilityLabel("Содержание")
                    
                    controlButton(icon: "textformat.size", action: { viewModel.showSettings.toggle() })
                        .accessibilityLabel("Настройки текста")
                    
                    controlButton(icon: "book.closed", action: { viewModel.showGlossary.toggle() })
                        .accessibilityLabel("Глоссарий")
                    
                    controlButton(icon: "highlighter", action: { viewModel.showAnnotationsList.toggle() })
                        .accessibilityLabel("Заметки и выделения")
                    
                    translationButton
                        .accessibilityLabel(viewModel.showTranslationMode ? "Выключить перевод" : "Включить перевод")
                    
                    // Progress embedded in the pill
                    Button {
                        Haptics.light()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            showProgressSlider.toggle()
                        }
                    } label: {
                        Text(isPagedMode && !viewModel.pages.isEmpty ? "\(viewModel.currentPageIndex + 1)/\(viewModel.pages.count)" : "\(Int(calculateProgress() * 100))%")
                            .font(.caption.monospacedDigit())
                            .fontWeight(.bold)
                            .foregroundColor(theme.textColor)
                            .frame(minWidth: 32)
                            .frame(height: 38)
                            .background(showProgressSlider ? theme.textColor.opacity(0.1) : Color.clear)
                            .cornerRadius(8)
                    }
                    .accessibilityLabel("Показать прогресс чтения")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8) // Thinner padding
                .liquidGlass(cornerRadius: 26) // Slightly smaller radius to match
            }
            .padding(.bottom, 8) // Moved it lower (previously 20)
            
            if let error = translationManager.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.white)
                    .padding(12)
                    .background(Color.red.opacity(0.8))
                    .cornerRadius(12)
                    .padding(.horizontal)
                    .onTapGesture {
                        translationManager.errorMessage = nil
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
    
    private var progressSliderView: some View {
        VStack(spacing: 10) {
            HStack {
                Button {
                    Haptics.light()
                    navigateToPreviousChapter()
                } label: {
                    Image(systemName: "chevron.left.2")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(hasPreviousChapter ? theme.textColor : theme.textColor.opacity(0.3))
                }
                .disabled(!hasPreviousChapter)
                
                Spacer()
                
                VStack(spacing: 2) {
                    Text(currentChapterName)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundColor(theme.textColor)
                        .lineLimit(1)
                    
                    if !timeLeftInChapter.isEmpty {
                        Text(timeLeftInChapter)
                            .font(.caption2)
                            .foregroundColor(theme.textColor.opacity(0.6))
                    }
                }
                
                Spacer()
                
                Button {
                    Haptics.light()
                    navigateToNextChapter()
                } label: {
                    Image(systemName: "chevron.right.2")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(hasNextChapter ? theme.textColor : theme.textColor.opacity(0.3))
                }
                .disabled(!hasNextChapter)
            }
            
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(theme.textColor.opacity(0.1))
                    .frame(height: 4)
                    .cornerRadius(2)
                
                if let content = viewModel.bookContent {
                    let total = Double(content.paragraphs.count)
                    ForEach(content.chapters.dropFirst()) { chapter in
                        let position = Double(chapter.startIndex) / total
                        Rectangle()
                            .fill(theme.textColor.opacity(0.3))
                            .frame(width: 2, height: 8)
                            .offset(x: 300 * position)
                    }
                }
            }
            .overlay(
                 HStack(spacing: 12) {
                    Text(isPagedMode && !viewModel.pages.isEmpty ? "1" : "0%")
                        .font(.caption2)
                        .foregroundColor(theme.textColor.opacity(0.6))
                    
                    Slider(
                        value: $sliderProgress,
                        in: 0...1,
                        onEditingChanged: { editing in
                            isDraggingSlider = editing
                            if editing {
                                Haptics.selection()
                            } else {
                                Haptics.soft()
                                navigateToProgress(sliderProgress)
                            }
                        }
                    )
                    .tint(theme.tintColor)
                    
                    Text(isPagedMode && !viewModel.pages.isEmpty ? "\(viewModel.pages.count)" : "100%")
                        .font(.caption2)
                        .foregroundColor(theme.textColor.opacity(0.6))
                }
            )
            
            if isDraggingSlider {
                let previewText = isPagedMode
                    ? "Страница \(previewPageNumber) из \(viewModel.pages.count)"
                    : "Параграф \(previewParagraphNumber) из \(viewModel.bookContent?.paragraphs.count ?? 0)"
                
                Text(previewText)
                    .font(.caption)
                    .foregroundColor(theme.textColor.opacity(0.7))
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .liquidGlass(cornerRadius: 20, highlightOpacity: 0.2)
        .padding(.horizontal, 16)
    }
    
    private func controlButton(icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.light()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 20))
                .frame(width: 38, height: 38)
                .foregroundColor(theme.textColor)
        }
    }
    
    private var translationButton: some View {
        Button {
            Haptics.medium()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                translationManager.toggleTranslation()
            }
        } label: {
            ZStack {
                if translationManager.isTranslating && translationManager.displayMode != .off {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: "globe")
                        .font(.system(size: 20))
                        .symbolVariant(translationManager.displayMode != .off ? .fill : .none)
                }
            }
            .frame(width: 38, height: 38)
            .background(translationManager.displayMode != .off ? modeColor.opacity(0.1) : Color.clear)
            .foregroundColor(translationManager.displayMode != .off ? modeColor : theme.textColor)
            .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }
    
    private var modeColor: Color {
        switch translationManager.displayMode {
        case .off: return theme.textColor
        case .replace: return .blue
        case .parallel: return .purple
        }
    }
    
    private func calculateProgress() -> Double {
        if !viewModel.pages.isEmpty {
             return Double(viewModel.currentPageIndex + 1) / Double(viewModel.pages.count)
        } else {
            let total = viewModel.bookContent?.paragraphs.count ?? viewModel.book.totalParagraphs
            return total > 0 ? Double(viewModel.currentVisibleIndex) / Double(total) : 0
        }
    }
    
    private var previewPageNumber: Int {
        let pageCount = viewModel.pages.count
        guard pageCount > 0 else { return 1 }
        return max(1, min(Int(sliderProgress * Double(pageCount)) + 1, pageCount))
    }
    
    private var previewParagraphNumber: Int {
        let total = viewModel.bookContent?.paragraphs.count ?? 0
        guard total > 0 else { return 1 }
        return max(1, min(Int(sliderProgress * Double(total)) + 1, total))
    }
    
    private var currentChapterName: String {
        guard let content = viewModel.bookContent else { return "Книга" }
        let currentPara = viewModel.currentVisibleIndex
        let chapter = content.chapters.last { $0.startIndex <= currentPara }
        return chapter?.title ?? "Текст"
    }
    
    private var timeLeftInChapter: String {
        guard let content = viewModel.bookContent else { return "" }
        let currentPara = viewModel.currentVisibleIndex
        let chapters = content.chapters
        guard let currentChapterIndex = chapters.lastIndex(where: { $0.startIndex <= currentPara }) else { return "" }
        let nextChapterStart = (currentChapterIndex + 1 < chapters.count) 
            ? chapters[currentChapterIndex + 1].startIndex 
            : content.paragraphs.count
        let paragraphsLeft = nextChapterStart - currentPara
        if paragraphsLeft <= 0 { return "Глава прочитана" }
        let wordsLeft = paragraphsLeft * 40
        let minutesLeft = max(1, wordsLeft / wordsPerMinute)
        if minutesLeft > 60 {
             return "Осталось > 1 ч"
        } else {
             return "Осталось \(minutesLeft) мин"
        }
    }
    
    private var hasPreviousChapter: Bool {
        guard let content = viewModel.bookContent, !content.chapters.isEmpty else { return false }
        let currentPara = viewModel.currentVisibleIndex
        return content.chapters.first { $0.startIndex < currentPara } != nil
    }
    
    private var hasNextChapter: Bool {
        guard let content = viewModel.bookContent, !content.chapters.isEmpty else { return false }
        let currentPara = viewModel.currentVisibleIndex
        return content.chapters.first { $0.startIndex > currentPara } != nil
    }
    
    private func navigateToPreviousChapter() {
        guard let content = viewModel.bookContent else { return }
        let currentPara = viewModel.currentVisibleIndex
        let previousChapter = content.chapters
            .filter { $0.startIndex < currentPara - 5 } 
            .last
        if let chapter = previousChapter {
            viewModel.navigateToParagraph(chapter.startIndex, isPagedMode: isPagedMode)
            sliderProgress = calculateProgress()
        }
    }
    
    private func navigateToNextChapter() {
        guard let content = viewModel.bookContent else { return }
        let currentPara = viewModel.currentVisibleIndex
        let nextChapter = content.chapters.first { $0.startIndex > currentPara }
        if let chapter = nextChapter {
            viewModel.navigateToParagraph(chapter.startIndex, isPagedMode: isPagedMode)
            sliderProgress = calculateProgress()
        }
    }
    
    private func navigateToProgress(_ progress: Double) {
        if isPagedMode {
            let pageCount = viewModel.pages.count
            guard pageCount > 0 else { return }
            let targetPage = max(0, min(Int(progress * Double(pageCount)), pageCount - 1))
            viewModel.currentPageIndex = targetPage
        } else {
            let total = viewModel.bookContent?.paragraphs.count ?? 0
            guard total > 0 else { return }
            let targetParagraph = max(0, min(Int(progress * Double(total)), total - 1))
            viewModel.navigateToParagraph(targetParagraph, isPagedMode: false)
        }
    }
}
