import Foundation
import UIKit
import SwiftUI

class AnnotationsExportService {
    
    // MARK: - Markdown Export
    
    func exportMarkdown(
        bookTitle: String,
        bookAuthor: String,
        annotations: [SDAnnotation],
        chapters: [Chapter] = []
    ) -> URL? {
        var md = "# Заметки: «\(bookTitle)»\n"
        md += "*\(bookAuthor)*\n\n"
        md += "---\n\n"
        
        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .medium
        dateFormatter.timeStyle = .short
        dateFormatter.locale = Locale(identifier: "ru_RU")
        
        for annotation in annotations {
            let colorEmoji: String
            switch annotation.color {
            case .yellow: colorEmoji = "🟡"
            case .green: colorEmoji = "🟢"
            case .blue: colorEmoji = "🔵"
            case .pink: colorEmoji = "🩷"
            case .purple: colorEmoji = "🟣"
            }
            
            md += "\(colorEmoji) **\(annotation.type == .note ? "Заметка" : "Выделение")**\n\n"
            md += "> \(annotation.text)\n\n"
            
            if let note = annotation.note, !note.isEmpty {
                md += "📝 \(note)\n\n"
            }
            
            md += "*\(dateFormatter.string(from: annotation.createdAt))*\n\n"
            md += "---\n\n"
        }
        
        // Write to temp file
        let fileName = "Заметки — \(bookTitle).md"
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        
        do {
            try md.write(to: tempURL, atomically: true, encoding: .utf8)
            return tempURL
        } catch {
            return nil
        }
    }
    
    // MARK: - PDF Export
    
    func exportPDF(
        bookTitle: String,
        bookAuthor: String,
        annotations: [SDAnnotation],
        chapters: [Chapter] = []
    ) -> URL? {
        let pageWidth: CGFloat = 595.0  // A4
        let pageHeight: CGFloat = 842.0
        let margin: CGFloat = 50.0
        let contentWidth = pageWidth - margin * 2
        
        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .medium
        dateFormatter.locale = Locale(identifier: "ru_RU")
        
        let pdfRenderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight))
        
        let data = pdfRenderer.pdfData { context in
            context.beginPage()
            var yOffset: CGFloat = margin
            
            // Title
            let titleFont = UIFont.systemFont(ofSize: 24, weight: .bold)
            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: titleFont,
                .foregroundColor: UIColor.black
            ]
            let titleStr = "Заметки: «\(bookTitle)»"
            let titleRect = CGRect(x: margin, y: yOffset, width: contentWidth, height: 40)
            titleStr.draw(in: titleRect, withAttributes: titleAttrs)
            yOffset += 40
            
            // Author
            let authorFont = UIFont.italicSystemFont(ofSize: 14)
            let authorAttrs: [NSAttributedString.Key: Any] = [
                .font: authorFont,
                .foregroundColor: UIColor.darkGray
            ]
            bookAuthor.draw(at: CGPoint(x: margin, y: yOffset), withAttributes: authorAttrs)
            yOffset += 30
            
            // Separator
            let separatorPath = UIBezierPath()
            separatorPath.move(to: CGPoint(x: margin, y: yOffset))
            separatorPath.addLine(to: CGPoint(x: pageWidth - margin, y: yOffset))
            UIColor.lightGray.setStroke()
            separatorPath.lineWidth = 0.5
            separatorPath.stroke()
            yOffset += 20
            
            let quoteFont = UIFont(name: "Georgia", size: 12) ?? UIFont.systemFont(ofSize: 12)
            let noteFont = UIFont.systemFont(ofSize: 11)
            let dateFont = UIFont.systemFont(ofSize: 9)
            
            for annotation in annotations {
                // Check if we need a new page
                if yOffset > pageHeight - margin - 100 {
                    context.beginPage()
                    yOffset = margin
                }
                
                // Color bar
                let barColor = UIColor(annotation.color.color)
                let barRect = CGRect(x: margin, y: yOffset, width: 4, height: 60)
                barColor.setFill()
                UIBezierPath(roundedRect: barRect, cornerRadius: 2).fill()
                
                // Quoted text
                let quoteAttrs: [NSAttributedString.Key: Any] = [
                    .font: quoteFont,
                    .foregroundColor: UIColor.darkGray
                ]
                let quoteText = annotation.text
                let quoteRect = CGRect(x: margin + 12, y: yOffset, width: contentWidth - 12, height: .greatestFiniteMagnitude)
                let quoteBounding = (quoteText as NSString).boundingRect(with: quoteRect.size, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: quoteAttrs, context: nil)
                (quoteText as NSString).draw(in: CGRect(x: margin + 12, y: yOffset, width: contentWidth - 12, height: quoteBounding.height), withAttributes: quoteAttrs)
                yOffset += quoteBounding.height + 6
                
                // Note text
                if let note = annotation.note, !note.isEmpty {
                    let noteAttrs: [NSAttributedString.Key: Any] = [
                        .font: noteFont,
                        .foregroundColor: UIColor.black
                    ]
                    let notePrefix = "📝 \(note)"
                    let noteRect = CGRect(x: margin + 12, y: yOffset, width: contentWidth - 12, height: .greatestFiniteMagnitude)
                    let noteBounding = (notePrefix as NSString).boundingRect(with: noteRect.size, options: [.usesLineFragmentOrigin], attributes: noteAttrs, context: nil)
                    (notePrefix as NSString).draw(in: CGRect(x: margin + 12, y: yOffset, width: contentWidth - 12, height: noteBounding.height), withAttributes: noteAttrs)
                    yOffset += noteBounding.height + 4
                }
                
                // Date
                let dateStr = dateFormatter.string(from: annotation.createdAt)
                let dateAttrs: [NSAttributedString.Key: Any] = [
                    .font: dateFont,
                    .foregroundColor: UIColor.lightGray
                ]
                dateStr.draw(at: CGPoint(x: margin + 12, y: yOffset), withAttributes: dateAttrs)
                yOffset += 20
                
                // Separator
                let sepPath = UIBezierPath()
                sepPath.move(to: CGPoint(x: margin + 12, y: yOffset))
                sepPath.addLine(to: CGPoint(x: pageWidth - margin, y: yOffset))
                UIColor(white: 0.85, alpha: 1.0).setStroke()
                sepPath.lineWidth = 0.5
                sepPath.stroke()
                yOffset += 16
            }
        }
        
        let fileName = "Заметки — \(bookTitle).pdf"
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        
        do {
            try data.write(to: tempURL)
            return tempURL
        } catch {
            return nil
        }
    }
}
