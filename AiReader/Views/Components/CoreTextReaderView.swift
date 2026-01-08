//
//  CoreTextReaderView.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import SwiftUI
import UIKit

struct CoreTextReaderView: UIViewRepresentable {
    let page: RenderPage
    let theme: ReaderTheme
    // Action when user taps on text. Returns global char index and paragraph ID
    var onTap: ((Int, UUID?) -> Void)?
    
    func makeUIView(context: Context) -> _CoreTextView {
        let view = _CoreTextView()
        view.backgroundColor = UIColor(theme.backgroundColor)
        
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        view.addGestureRecognizer(tap)
        
        return view
    }
    
    func updateUIView(_ uiView: _CoreTextView, context: Context) {
        uiView.page = page
        uiView.backgroundColor = UIColor(theme.backgroundColor)
        context.coordinator.page = page
        context.coordinator.onTap = onTap
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }
    
    // MARK: - Coordinator
    class Coordinator: NSObject {
        var page: RenderPage?
        var onTap: ((Int, UUID?) -> Void)?
        
        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let page = page, let view = gesture.view as? _CoreTextView, let onTap = onTap else { return }
            
            let point = gesture.location(in: view)
            // Adjust for drawing origin
            let offsetPoint = CGPoint(x: point.x - page.contentInsets.left, y: point.y - page.contentInsets.top)
            
            // Find character index
            guard let lm = page.textContainer.layoutManager else { return }
            
            // Convert point to container coordinates
            let index = lm.characterIndex(for: offsetPoint, in: page.textContainer, fractionOfDistanceBetweenInsertionPoints: nil)
            
            // Check if index is valid within the text length
            if index < page.textStorage.length {
                // Get attributes to find paragraph ID
                let paragraphId = page.textStorage.attribute(.paragraphId, at: index, effectiveRange: nil) as? UUID
                
                // Return global index (relative to storage, which IS global for the book)
                onTap(index, paragraphId)
            }
        }
    }
}

// MARK: - Internal UIView
class _CoreTextView: UIView {
    var page: RenderPage? {
        didSet {
            setNeedsDisplay()
        }
    }
    
    override func draw(_ rect: CGRect) {
        guard let page = page, let lm = page.textContainer.layoutManager else { return }
        
        // Get the glyph range for this page's text container
        let range = lm.glyphRange(for: page.textContainer)
        
        // Calculate origin with insets
        let origin = CGPoint(x: page.contentInsets.left, y: page.contentInsets.top)
        
        // Draw background and glyphs
        lm.drawBackground(forGlyphRange: range, at: origin)
        lm.drawGlyphs(forGlyphRange: range, at: origin)
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isOpaque = true
        self.contentMode = .redraw
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        self.isOpaque = true
        self.contentMode = .redraw
    }
}

