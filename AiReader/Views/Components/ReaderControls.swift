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
                HStack(spacing: 12) {
                    Button(action: onDismiss) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(theme.textColor)
                            .frame(width: 44, height: 44)
                    }
                    
                    // Simple progress display
                    Text(isPagedMode && !viewModel.pages.isEmpty ? "\(viewModel.currentPageIndex + 1)/\(viewModel.pages.count)" : "\(Int(calculateProgress() * 100))%")
                        .font(.subheadline.monospacedDigit())
                        .fontWeight(.semibold)
                        .foregroundColor(theme.textColor.opacity(0.8))
                        .padding(.trailing, 12)
                }
                .liquidGlass(cornerRadius: 22, highlightOpacity: 0.3)
                
                Spacer()
                
                // Top Right Tools
                HStack(spacing: 4) {
                    Button {
                        Haptics.light()
                        viewModel.showGlossary.toggle()
                    } label: {
                        Image(systemName: "book.closed")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(theme.textColor)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Глоссарий")
                    
                    Button {
                        Haptics.light()
                        viewModel.showAnnotationsList.toggle()
                    } label: {
                        Image(systemName: "highlighter")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(theme.textColor)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Заметки и выделения")
                    
                    Button {
                        Haptics.light()
                        onShowSearch()
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(theme.textColor)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Поиск")
                }
                .padding(.horizontal, 4)
                .liquidGlass(cornerRadius: 22, highlightOpacity: 0.3)
            }
            .padding(.horizontal)
        }
        .padding(.top, 8) // Small top padding, relying on safe area
    }
    
    private var bottomBar: some View {
        VStack(spacing: 12) {
            VStack(spacing: 12) {
                // Progress line without text
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(theme.textColor.opacity(0.15))
                        
                        Rectangle()
                            .fill(theme.textColor.opacity(0.8))
                            .frame(width: max(0, geo.size.width * CGFloat(calculateProgress())))
                    }
                }
                .frame(height: 3) // Thicker to support visual weight
                .cornerRadius(1.5)
                .padding(.horizontal, 32)
                
                HStack(spacing: 24) { // Larger spacing
                    controlButton(icon: "list.bullet", action: { viewModel.showTOC.toggle() })
                        .accessibilityLabel("Содержание")
                    
                    controlButton(icon: "textformat.size", action: { viewModel.showSettings.toggle() })
                        .accessibilityLabel("Настройки текста")
                    
                    translationButton
                        .accessibilityLabel(viewModel.showTranslationMode ? "Выключить перевод" : "Включить перевод")
                }
                .padding(.horizontal, 24) // More horizontal padding
                .padding(.vertical, 10) // Slightly thicker padding
                .liquidGlass(cornerRadius: 30) // Larger corner radius matched with thicker padding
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
    
    
    private func controlButton(icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.light()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 22)) // Reverted to slightly larger icons
                .frame(width: 44, height: 44) // Normal touch target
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
                        .font(.system(size: 22)) // Reverted to slightly larger icons
                        .symbolVariant(translationManager.displayMode != .off ? .fill : .none)
                }
            }
            .frame(width: 44, height: 44) // Normal touch target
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
    
    
}
