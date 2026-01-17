import SwiftUI

struct ReaderControls: View {
    @ObservedObject var viewModel: ReaderViewModel
    @ObservedObject var translationManager: TranslationManager
    var theme: ReaderTheme
    var themeName: String
    var isPagedMode: Bool
    var onDismiss: () -> Void
    var onShowSearch: () -> Void // New callback
    
    @State private var showProgressSlider = false
    @State private var sliderProgress: Double = 0.0
    @State private var isDraggingSlider = false
    
    // Average reading speed (words per minute)
    private let wordsPerMinute = 200
    
    var body: some View {
        ZStack {
            VStack {
                topBar
                    .transition(.move(edge: .top).combined(with: .opacity))
                Spacer()
                bottomBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: viewModel.showControls)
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
        HStack {
            Button(action: onDismiss) {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .bold))
                    Text("С полки")
                        .font(.caption)
                        .fontWeight(.medium)
                }
                .foregroundColor(theme.textColor)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
                .cornerRadius(20)
                .shadow(color: .black.opacity(0.1), radius: 5, y: 2)
            }
            
            Spacer()
            
            // Search Button
            Button(action: {
                Haptics.light()
                onShowSearch()
            }) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(theme.textColor)
                    .padding(10)
                    .background(.ultraThinMaterial)
                    .clipShape(Circle())
                    .shadow(color: .black.opacity(0.1), radius: 5, y: 2)
            }
        
            HStack(spacing: 8) {
                Image(systemName: "book.fill")
                    .font(.caption)
                
                let progress = calculateProgress()
                
                Text("\(Int(progress * 100))%")
                    .font(.caption.monospacedDigit())
                    .fontWeight(.semibold)
            }
            .foregroundColor(theme.textColor.opacity(0.8))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)
            .cornerRadius(20)
            .shadow(color: .black.opacity(0.1), radius: 5, y: 2)
            .accessibilityLabel("Прогресс чтения \(Int(calculateProgress() * 100)) процентов")
        }
        .padding(.horizontal)
        .padding(.top, 50)
    }
    
    private var bottomBar: some View {
        VStack(spacing: 12) {
            if showProgressSlider {
                progressSliderView
                    .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.95)))
            }
            
            HStack(spacing: 20) {
                controlButton(icon: "list.bullet") {
                    viewModel.showTOC.toggle()
                }
                .accessibilityLabel("Содержание")
                .accessibilityHint("Открывает список глав книги")
                
                divider
                
                controlButton(icon: "textformat.size") {
                    viewModel.showSettings.toggle()
                }
                .accessibilityLabel("Настройки текста")
                .accessibilityHint("Открывает меню настроек шрифта и темы")
                
                divider
                
                translationButton
                    .accessibilityLabel(viewModel.showTranslationMode ? "Выключить перевод" : "Включить перевод")
                    .accessibilityHint("Переключает перевод на русский язык")
                    .accessibilityValue(viewModel.showTranslationMode ? "Включен" : "Выключен")
            }
            .padding(8)
            .background(.ultraThinMaterial)
            .cornerRadius(32)
            .shadow(color: .black.opacity(0.15), radius: 10, y: 5)
            .padding(.bottom, 20)
            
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
                    
                    if let timeLeft = timeLeftInChapter {
                        Text(timeLeft)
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
                // Background Track
                Rectangle()
                    .fill(theme.textColor.opacity(0.1))
                    .frame(height: 4)
                    .cornerRadius(2)
                
                // Chapter Markers
                if let content = viewModel.bookContent {
                    let total = Double(content.paragraphs.count)
                    ForEach(content.chapters.dropFirst()) { chapter in
                        let position = Double(chapter.startIndex) / total
                        Rectangle()
                            .fill(theme.textColor.opacity(0.3))
                            .frame(width: 2, height: 8)
                            .offset(x: UIScreen.main.bounds.width * 0.8 * position) // approx width adjustment
                    }
                }
                
                // Progress Fill - handled by Slider mostly, but custom visual could be here
            }
            .overlay(
                 HStack(spacing: 12) {
                    Text("0%")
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
                    
                    Text("100%")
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
        .background(.ultraThinMaterial)
        .cornerRadius(20)
        .shadow(color: .black.opacity(0.1), radius: 8, y: 4)
        .padding(.horizontal, 16)
    }
    
    private func controlButton(icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.light()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 20))
                .frame(width: 44, height: 44)
                .foregroundColor(theme.textColor)
        }
    }
    
    private var divider: some View {
        Rectangle()
            .fill(theme.textColor.opacity(0.2))
            .frame(width: 1, height: 24)
    }
    
    private var translationButton: some View {
        Button {
            Haptics.medium()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                translationManager.cycleDisplayMode()
            }
            // Trigger translation if switching to a mode that needs it
            if translationManager.displayMode != .off {
                let currentPos = viewModel.currentVisibleIndex
                translationManager.ensureTranslation(for: currentPos)
            }
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    if translationManager.isTranslating && translationManager.displayMode != .off {
                        // Pulsing animation circle
                        Circle()
                            .fill(modeColor.opacity(0.3))
                            .frame(width: 28, height: 28)
                            .scaleEffect(translationManager.isTranslating ? 1.3 : 1.0)
                            .opacity(translationManager.isTranslating ? 0 : 0.5)
                            .animation(
                                .easeInOut(duration: 0.8)
                                .repeatForever(autoreverses: false),
                                value: translationManager.isTranslating
                            )
                        
                        ProgressView()
                            .scaleEffect(0.7)
                            .tint(modeColor)
                    } else {
                        Image(systemName: modeIcon)
                            .font(.system(size: 18))
                            .symbolEffect(.bounce, value: translationManager.displayMode)
                    }
                }
                .frame(width: 24, height: 24)
                
                Text(modeLabel)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(modeBackground)
            .foregroundColor(translationManager.displayMode != .off ? modeColor : theme.textColor)
            .scaleEffect(translationManager.displayMode != .off ? 1.02 : 1.0)
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: translationManager.displayMode)
    }
    
    // MARK: - Mode Display Properties
    
    private var modeIcon: String {
        switch translationManager.displayMode {
        case .off: return "globe"
        case .replace: return "globe.europe.africa.fill"
        case .parallel: return "rectangle.split.1x2.fill"
        }
    }
    
    private var modeLabel: String {
        switch translationManager.displayMode {
        case .off: return "EN"
        case .replace: return "RU"
        case .parallel: return "EN|RU"
        }
    }
    
    private var modeColor: Color {
        switch translationManager.displayMode {
        case .off: return theme.textColor
        case .replace: return .blue
        case .parallel: return .purple
        }
    }
    
    @ViewBuilder
    private var modeBackground: some View {
        switch translationManager.displayMode {
        case .off:
            Capsule()
                .fill(theme.textColor.opacity(0.08))
        case .replace:
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color.blue.opacity(0.25), Color.purple.opacity(0.15)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    Capsule()
                        .strokeBorder(Color.blue.opacity(0.3), lineWidth: 1)
                )
        case .parallel:
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color.purple.opacity(0.25), Color.indigo.opacity(0.15)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    Capsule()
                        .strokeBorder(Color.purple.opacity(0.3), lineWidth: 1)
                )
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
    
    private var timeLeftInChapter: String? {
        guard let content = viewModel.bookContent else { return nil }
        
        let currentPara = viewModel.currentVisibleIndex
        
        // Find current chapter end
        let chapters = content.chapters
        guard let currentChapterIndex = chapters.lastIndex(where: { $0.startIndex <= currentPara }) else { return nil }
        
        let nextChapterStart = (currentChapterIndex + 1 < chapters.count) 
            ? chapters[currentChapterIndex + 1].startIndex 
            : content.paragraphs.count
        
        let paragraphsLeft = nextChapterStart - currentPara
        if paragraphsLeft <= 0 { return "Глава прочитана" }
        
        // Roughly 30 words per paragraph on average (can vary wildly, but it's an estimate)
        // Better: Estimate based on actual word count if possible, but paragraph count is faster
        // Let's assume average paragraph is 30 words.
        let wordsLeft = paragraphsLeft * 40 // Adjusted for typical book paragraph size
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

