//
//  AboutView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/06.
//

import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 16) {
                        Image(systemName: "book.pages.fill")
                            .font(.system(size: 60))
                            .foregroundStyle(.blue.gradient)
                            .padding(.top, 20)
                        
                        VStack(spacing: 4) {
                            Text("AiReader")
                                .font(.title.bold())
                            Text("Версия 1.0.0")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
                
                Section(header: Text("О приложении")) {
                    Text("AiReader — это современная читалка с поддержкой AI-перевода и умного анализа текста.")
                        .font(.body)
                }
                
                Section(header: Text("Разработчик")) {
                    Link("GitHub Репозиторий", destination: URL(string: "https://github.com/yourusername/aireader")!)
                    HStack {
                        Text("Дизайн и код")
                        Spacer()
                        Text("AI Assistant")
                            .foregroundStyle(.secondary)
                    }
                }
                
                Section {
                    Text("© 2026 AiReader. Все права защищены.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .listRowBackground(Color.clear)
                }
            }
            .navigationTitle("О программе")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    AboutView()
}
