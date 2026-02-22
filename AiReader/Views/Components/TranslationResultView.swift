import SwiftUI
import AVFoundation
import os

struct TranslationResultView: View {
    let originalText: String
    let translation: String
    let onClose: () -> Void
    
    @State private var isSpeaking = false
    @State private var synthesizer = AVSpeechSynthesizer()
    @State private var showShareSheet = false
    @State private var copiedId: String? = nil
    @State private var animationProgress: CGFloat = 0
    
    var body: some View {
        ZStack {
            // Background blur
            Rectangle()
                .liquidGlass(cornerRadius: 0, highlightOpacity: 0.1)
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Header
                HStack {
                    Text("Translation")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundColor(.primary.opacity(0.8))
                    
                    Spacer()
                    
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(.tertiary)
                            .symbolRenderingMode(.hierarchical)
                    }
                }
                .padding(.horizontal)
                .padding(.top, 20)
                .padding(.bottom, 10)
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 30) {
                        
                        // Original Text Section
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Label("ОРИГИНАЛ", systemImage: "book.closed")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.secondary)
                                
                                Spacer()
                                
                                ActionButtons(
                                    text: originalText,
                                    language: "en-US", // Assuming English pending detection
                                    onCopy: { handleCopy(id: "original") },
                                    isCopied: copiedId == "original"
                                )
                            }
                            
                            Text(originalText)
                                .font(.system(.body, design: .serif))
                                .lineSpacing(6)
                                .foregroundColor(.primary.opacity(0.9))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(20)
                        .background(
                            RoundedRectangle(cornerRadius: 24)
                                .fill(Color.secondary.opacity(0.05))
                        )
                        
                        // Translation Section (The Hero)
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Label("AI ПЕРЕВОД", systemImage: "sparkles")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(
                                        LinearGradient(
                                            colors: [.blue, .purple],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                
                                Spacer()
                                
                                ActionButtons(
                                    text: translation,
                                    language: "ru-RU", // Assuming Russian target
                                    onCopy: { handleCopy(id: "translation") },
                                    isCopied: copiedId == "translation"
                                )
                            }
                            
                            Text(translation)
                                .font(.system(.title3, design: .rounded)) // Larger, friendly font
                                .fontWeight(.medium)
                                .lineSpacing(6)
                                .foregroundColor(.primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .opacity(animationProgress)
                                .offset(y: (1 - animationProgress) * 10)
                        }
                        .padding(24)
                        .background(
                            ZStack {
                                RoundedRectangle(cornerRadius: 28)
                                    .fill(Color.blue.opacity(0.08))
                                
                                RoundedRectangle(cornerRadius: 28)
                                    .strokeBorder(
                                        LinearGradient(
                                            colors: [.blue.opacity(0.3), .purple.opacity(0.3)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        ),
                                        lineWidth: 1
                                    )
                            }
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 28)
                                .stroke(Color.white.opacity(0.2), lineWidth: 1)
                                .blendMode(.overlay)
                        )
                    }
                    .padding(20)
                }
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.6).delay(0.1)) {
                animationProgress = 1
            }
        }
    }
    
    private func handleCopy(id: String) {
        withAnimation {
            copiedId = id
        }
        
        // Reset after delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            withAnimation {
                if copiedId == id {
                    copiedId = nil
                }
            }
        }
    }
}

// Subview for action buttons to keep main view clean
struct ActionButtons: View {
    let text: String
    let language: String
    let onCopy: () -> Void
    let isCopied: Bool
    
    @State private var isSpeaking = false
    @State private var synthesizer = AVSpeechSynthesizer()
    
    var body: some View {
        HStack(spacing: 12) {
            // Share Button
            ShareLink(item: text) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            
            // Speak Button
            Button(action: toggleSpeech) {
                Image(systemName: isSpeaking ? "stop.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(isSpeaking ? .red : .secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            
            // Copy Button
            Button(action: {
                UIPasteboard.general.string = text
                onCopy()
            }) {
                HStack(spacing: 4) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 14))
                    if isCopied {
                        Text("Copied")
                            .font(.system(size: 10, weight: .bold))
                    }
                }
                .foregroundStyle(isCopied ? .green : .secondary)
                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isCopied)
            }
        }
        .padding(8)
        .background(
            Capsule()
                .liquidGlass(cornerRadius: 30, highlightOpacity: 0.2)
        )
    }
    
    private func toggleSpeech() {
        if isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
            isSpeaking = false
        } else {
            // Configure Audio Session
            do {
                let audioSession = AVAudioSession.sharedInstance()
                try audioSession.setCategory(.playback, mode: .spokenAudio, options: [])
                try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
            } catch {
                Log.error("Failed to configure audio session: \(error)", category: Log.general)
            }
            
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = AVSpeechSynthesisVoice(language: language)
            utterance.rate = 0.5
            
            synthesizer.speak(utterance)
            isSpeaking = true
            
            // Dumb way to detect finish, but AVSpeechSynthesizerDelegate is complex for SwiftUI views
            // For a "wow" prototype, toggle back manually or relies on user stopping.
            // A meaningful improvement would be to wrap this in a Coordinator if strictly needed.
            // For now, toggle state simply reflects "user pressed play".
        }
    }
}

#Preview {
    ZStack {
        Color.black.ignoresSafeArea() // Simulating dark mode/reader context
        TranslationResultView(
            originalText: "Generative AI is a type of artificial intelligence technology that can produce various types of content, including text, imagery, audio and synthetic data.",
            translation: "Генеративный ИИ — это тип технологии искусственного интеллекта, который может создавать различные типы контента, включая текст, изображения, аудио и синтетические данные.",
            onClose: {}
        )
    }
}
