//
//  ToastView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/11.
//

import SwiftUI

// MARK: - Toast Type
enum ToastType {
    case success
    case error
    case info
    case warning
    
    var color: Color {
        switch self {
        case .success: return .green
        case .error: return .red
        case .info: return .blue
        case .warning: return .orange
        }
    }
    
    var icon: String {
        switch self {
        case .success: return "checkmark.circle.fill"
        case .error: return "xmark.circle.fill"
        case .info: return "info.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        }
    }
}

// MARK: - Toast Item
struct ToastItem: Identifiable, Equatable {
    let id = UUID()
    let message: String
    let type: ToastType
    var duration: TimeInterval = 3.0
    
    static func == (lhs: ToastItem, rhs: ToastItem) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Toast View
struct ToastView: View {
    let item: ToastItem
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.type.icon)
                .font(.system(size: 20, weight: .semibold))
            
            Text(item.message)
                .font(.subheadline)
                .fontWeight(.medium)
                .multilineTextAlignment(.leading)
                .lineLimit(2)
        }
        .foregroundColor(.white)
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(
            Capsule()
                .fill(item.type.color.gradient)
                .shadow(color: item.type.color.opacity(0.3), radius: 10, x: 0, y: 5)
        )
    }
}

// MARK: - Toast Container (View Modifier)
struct ToastModifier: ViewModifier {
    @Binding var toast: ToastItem?
    
    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let toast = toast {
                    ToastView(item: toast)
                        .padding(.top, 60)
                        .transition(.asymmetric(
                            insertion: .move(edge: .top).combined(with: .opacity),
                            removal: .opacity
                        ))
                        .onAppear {
                            scheduleHide(toast)
                        }
                        .onTapGesture {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                self.toast = nil
                            }
                        }
                        .zIndex(100)
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: toast)
    }
    
    private func scheduleHide(_ item: ToastItem) {
        DispatchQueue.main.asyncAfter(deadline: .now() + item.duration) {
            if self.toast?.id == item.id {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    self.toast = nil
                }
            }
        }
    }
}

// MARK: - View Extension
extension View {
    func toast(_ item: Binding<ToastItem?>) -> some View {
        self.modifier(ToastModifier(toast: item))
    }
}

// MARK: - Import Loading Overlay
struct ImportLoadingOverlay: View {
    let isPresented: Bool
    let message: String
    
    var body: some View {
        if isPresented {
            ZStack {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                
                VStack(spacing: 20) {
                    ProgressView()
                        .scaleEffect(1.5)
                        .tint(.white)
                    
                    Text(message)
                        .font(.headline)
                        .foregroundColor(.white)
                }
                .padding(30)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(.ultraThinMaterial)
                )
                .shadow(radius: 20)
            }
            .transition(.opacity)
        }
    }
}

// MARK: - Previews
#Preview("Success Toast") {
    ZStack {
        Color.gray.opacity(0.2).ignoresSafeArea()
        
        Text("Content")
    }
    .toast(.constant(ToastItem(message: "Книга успешно добавлена!", type: .success)))
}

#Preview("Error Toast") {
    ZStack {
        Color.gray.opacity(0.2).ignoresSafeArea()
        
        Text("Content")
    }
    .toast(.constant(ToastItem(message: "Не удалось импортировать файл", type: .error)))
}

#Preview("Loading Overlay") {
    ZStack {
        Color.gray.opacity(0.2).ignoresSafeArea()
        
        Text("Content")
        
        ImportLoadingOverlay(isPresented: true, message: "Импорт книги...")
    }
}
