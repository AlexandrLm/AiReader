//
//  ReaderControls.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import SwiftUI

struct ReaderControls: View {
    @ObservedObject var viewModel: ReaderViewModel
    @ObservedObject var translationManager: TranslationManager
    var theme: ReaderTheme
    var themeName: String
    var onDismiss: () -> Void
    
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
        VStack {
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
    
    private func controlButton(icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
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
            viewModel.showTranslationMode.toggle()
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            if viewModel.showTranslationMode {
                // Trigger translation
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
    
    private func calculateProgress() -> Double {
        if !viewModel.pages.isEmpty {
            // Paged mode
             return Double(viewModel.currentPageIndex + 1) / Double(viewModel.pages.count)
        } else {
            // Scroll mode / loading
            let total = viewModel.book.totalParagraphs
            return total > 0 ? Double(viewModel.currentVisibleIndex) / Double(total) : 0
        }
    }
}
