//
//  ReaderControls.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//  Updated: 2026/01/11 - Added progress slider for quick navigation
//

import SwiftUI

/// Reader controls overlay with navigation, settings, and quick navigation slider
/// 
/// Improvements (2026-01-11):
/// - Added progress slider for fast navigation to any position
/// - Added current chapter display
/// - Added chapter forward/back buttons
/// - Haptic feedback on all interactions
struct ReaderControls: View {
    @ObservedObject var viewModel: ReaderViewModel
    @ObservedObject var translationManager: TranslationManager
    var theme: ReaderTheme
    var themeName: String
    var isPagedMode: Bool
    var onDismiss: () -> Void
    
    // Navigation slider state
    @State private var showProgressSlider = false
    @State private var sliderProgress: Double = 0.0
    @State private var isDraggingSlider = false
    
    var body: some View {
        ZStack {
            // Top Bar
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
            // Back Button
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
            
            // Progress Indicator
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
            // Progress Slider (expandable)
            if showProgressSlider {
                progressSliderView
                    .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.95)))
            }
            
            // Main Controls Row
            HStack(spacing: 20) {
                // TOC Button
                controlButton(icon: "list.bullet") {
                    viewModel.showTOC.toggle()
                }
                .accessibilityLabel("Содержание")
                .accessibilityHint("Открывает список глав книги")
                
                divider
                
                // Settings Button
                controlButton(icon: "textformat.size") {
                    viewModel.showSettings.toggle()
                }
                .accessibilityLabel("Настройки текста")
                .accessibilityHint("Открывает меню настроек шрифта и темы")
                
                divider
                
                // Navigation Slider Toggle
                controlButton(icon: showProgressSlider ? "slider.horizontal.below.rectangle" : "slider.horizontal.3") {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                        showProgressSlider.toggle()
                    }
                    if showProgressSlider {
                        sliderProgress = calculateProgress()
                    }
                }
                .accessibilityLabel(showProgressSlider ? "Скрыть навигацию" : "Показать навигацию")
                .accessibilityHint("Показывает слайдер для быстрой навигации по книге")
                
                divider
                
                // Translation Toggle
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
            
            // Error Toast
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
    
    // MARK: - Progress Slider
    
    private var progressSliderView: some View {
        VStack(spacing: 10) {
            // Chapter info
            HStack {
                // Previous chapter button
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
                
                // Current chapter name
                Text(currentChapterName)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(theme.textColor)
                    .lineLimit(1)
                
                Spacer()
                
                // Next chapter button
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
            
            // Slider with labels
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
                            // Apply navigation when drag ends
                            Haptics.soft()
                            navigateToProgress(sliderProgress)
                        }
                    }
                )
                .tint(theme.tintColor)
                .accessibilityLabel("Навигация по книге")
                .accessibilityValue("\(Int(sliderProgress * 100)) процентов")
                
                Text("100%")
                    .font(.caption2)
                    .foregroundColor(theme.textColor.opacity(0.6))
            }
            
            // Position preview during drag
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
    
    // MARK: - Helper Views
    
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
            viewModel.showTranslationMode.toggle()
            if viewModel.showTranslationMode {
                let currentPos = viewModel.currentVisibleIndex
                translationManager.ensureTranslation(for: currentPos)
            }
        } label: {
            HStack(spacing: 8) {
                if translationManager.isTranslating && viewModel.showTranslationMode {
                    ProgressView()
                        .scaleEffect(0.7)
                        .tint(themeName == "nord" ? .white : .blue)
                } else {
                    Image(systemName: viewModel.showTranslationMode ? "translate" : "globe")
                        .font(.system(size: 18))
                }
                
                Text(viewModel.showTranslationMode ? "RU" : "EN")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(viewModel.showTranslationMode ? Color.blue.opacity(0.2) : Color.clear)
            )
            .foregroundColor(viewModel.showTranslationMode ? .blue : theme.textColor)
        }
    }
    
    // MARK: - Calculations
    
    private func calculateProgress() -> Double {
        if !viewModel.pages.isEmpty {
            // Paged mode
             return Double(viewModel.currentPageIndex + 1) / Double(viewModel.pages.count)
        } else {
            // Scroll mode / loading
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
    
    // MARK: - Chapter Navigation
    
    private var currentChapterName: String {
        guard let content = viewModel.bookContent else { return "Книга" }
        
        let currentPara = viewModel.currentVisibleIndex
        let chapter = content.chapters.last { $0.startIndex <= currentPara }
        
        return chapter?.title ?? "Текст"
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
        // Find previous chapter
        let previousChapter = content.chapters
            .filter { $0.startIndex < currentPara - 5 } // -5 to avoid jumping to current chapter start
            .last
        
        if let chapter = previousChapter {
            viewModel.navigateToParagraph(chapter.startIndex, isPagedMode: isPagedMode)
            sliderProgress = calculateProgress()
        }
    }
    
    private func navigateToNextChapter() {
        guard let content = viewModel.bookContent else { return }
        
        let currentPara = viewModel.currentVisibleIndex
        // Find next chapter
        let nextChapter = content.chapters.first { $0.startIndex > currentPara }
        
        if let chapter = nextChapter {
            viewModel.navigateToParagraph(chapter.startIndex, isPagedMode: isPagedMode)
            sliderProgress = calculateProgress()
        }
    }
    
    private func navigateToProgress(_ progress: Double) {
        if isPagedMode {
            // Navigate to page
            let pageCount = viewModel.pages.count
            guard pageCount > 0 else { return }
            let targetPage = max(0, min(Int(progress * Double(pageCount)), pageCount - 1))
            viewModel.currentPageIndex = targetPage
        } else {
            // Navigate to paragraph
            let total = viewModel.bookContent?.paragraphs.count ?? 0
            guard total > 0 else { return }
            let targetParagraph = max(0, min(Int(progress * Double(total)), total - 1))
            viewModel.navigateToParagraph(targetParagraph, isPagedMode: false)
        }
    }
}

