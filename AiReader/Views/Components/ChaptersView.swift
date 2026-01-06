//
//  ChaptersView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import SwiftUI

struct ChaptersView: View {
    let chapters: [Chapter]
    let currentParagraphIndex: Int
    let onSelect: (Int) -> Void
    
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
             List {
                 if chapters.isEmpty {
                     Text("Содержание отсутствует")
                         .foregroundColor(.secondary)
                         .listRowBackground(Color.clear)
                 } else {
                     ForEach(chapters) { chapter in
                         Button {
                             onSelect(chapter.startIndex)
                         } label: {
                             HStack {
                                 Text(chapter.title)
                                     .font(.headline)
                                     .foregroundColor(.primary)
                                     .multilineTextAlignment(.leading)
                                 
                                 Spacer()
                                 
                                 // Highlight if current
                                 if currentParagraphIndex >= chapter.startIndex {
                                      // Logic for "current" is tricky without knowing next chapter start,
                                      // but we can just show a marker if it's PAST this point?
                                      // Or simple: Just show list
                                 }
                             }
                             .padding(.vertical, 4)
                         }
                     }
                 }
            }
            .navigationTitle("Содержание")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }
}
