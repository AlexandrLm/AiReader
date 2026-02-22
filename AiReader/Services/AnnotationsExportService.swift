import Foundation
import UIKit
import SwiftUI

class AnnotationsExportService {
    
    // MARK: - Markdown Export
    
    func exportMarkdown(
        bookTitle: String,
        bookAuthor: String,
        annotations: [SDAnnotation],
        chapters: [Chapter] = [],
        paragraphIndexMap: [UUID: Int] = [:]
    ) -> URL? {
        var md = "# Заметки: «\(bookTitle)»\n"
        md += "*\(bookAuthor)*\n\n"
        md += "---\n\n"
        
        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .medium
        dateFormatter.timeStyle = .short
        dateFormatter.locale = Locale(identifier: "ru_RU")
        
        // Group by chapter
        let grouped = groupAnnotations(annotations, chapters: chapters, paragraphIndexMap: paragraphIndexMap)
        
        for group in grouped {
            md += "## \(group.chapterTitle)\n\n"
            
            for annotation in group.annotations {
                let colorEmoji: String
                switch annotation.color {
                case .yellow: colorEmoji = "🟡"
                case .green: colorEmoji = "🟢"
                case .blue: colorEmoji = "🔵"
                case .pink: colorEmoji = "🩷"
                case .purple: colorEmoji = "🟣"
                }
                
                md += "\(colorEmoji) **\(annotation.type == .note ? "Заметка" : "Выделение")** (\(dateFormatter.string(from: annotation.createdAt)))\n\n"
                md += "> \(annotation.text)\n\n"
                
                if let note = annotation.note, !note.isEmpty {
                    md += "📝 **Коммент:** \(note)\n\n"
                }
                
                md += "---\n\n"
            }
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
        chapters: [Chapter] = [],
        paragraphIndexMap: [UUID: Int] = [:]
    ) -> URL? {
        let pageWidth: CGFloat = 595.0  // A4
        let pageHeight: CGFloat = 842.0
        let margin: CGFloat = 50.0
        let contentWidth = pageWidth - margin * 2
        
        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .medium
        dateFormatter.timeStyle = .short
        dateFormatter.locale = Locale(identifier: "ru_RU")
        
        let pdfRenderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight))
        
        // Group by chapter
        let grouped = groupAnnotations(annotations, chapters: chapters, paragraphIndexMap: paragraphIndexMap)
        
        let data = pdfRenderer.pdfData { context in
            context.beginPage()
            var yOffset: CGFloat = margin
            
            // Title
            let titleFont = UIFont.systemFont(ofSize: 22, weight: .bold)
            let titleAttrs: [NSAttributedString.Key: Any] = [.font: titleFont]
            let titleStr = "Заметки: «\(bookTitle)»"
            let titleBounding = (titleStr as NSString).boundingRect(with: CGSize(width: contentWidth, height: 100), options: .usesLineFragmentOrigin, attributes: titleAttrs, context: nil)
            titleStr.draw(in: CGRect(x: margin, y: yOffset, width: contentWidth, height: titleBounding.height), withAttributes: titleAttrs)
            yOffset += titleBounding.height + 10
            
            // Author
            let authorFont = UIFont.italicSystemFont(ofSize: 14)
            let authorAttrs: [NSAttributedString.Key: Any] = [.font: authorFont, .foregroundColor: UIColor.darkGray]
            bookAuthor.draw(at: CGPoint(x: margin, y: yOffset), withAttributes: authorAttrs)
            yOffset += 40
            
            let chapterFont = UIFont.systemFont(ofSize: 16, weight: .bold)
            let quoteFont = UIFont(name: "Georgia", size: 12) ?? UIFont.systemFont(ofSize: 12)
            let noteFont = UIFont.systemFont(ofSize: 12, weight: .medium)
            let dateFont = UIFont.monospacedDigitSystemFont(ofSize: 9, weight: .regular)
            
            for group in grouped {
                // Chapter Header
                if yOffset > pageHeight - margin - 60 {
                    context.beginPage()
                    yOffset = margin
                }
                
                let chapterAttrs: [NSAttributedString.Key: Any] = [.font: chapterFont, .foregroundColor: UIColor.gray]
                group.chapterTitle.uppercased().draw(at: CGPoint(x: margin, y: yOffset), withAttributes: chapterAttrs)
                yOffset += 30
                
                for annotation in group.annotations {
                    if yOffset > pageHeight - margin - 80 {
                        context.beginPage()
                        yOffset = margin
                    }
                    
                    let startY = yOffset
                    
                    // Note/Highlight Content
                    if let note = annotation.note, !note.isEmpty {
                        let noteAttrs: [NSAttributedString.Key: Any] = [.font: noteFont]
                        let noteRect = CGRect(x: margin + 12, y: yOffset, width: contentWidth - 12, height: 1000)
                        let noteBounding = (note as NSString).boundingRect(with: noteRect.size, options: .usesLineFragmentOrigin, attributes: noteAttrs, context: nil)
                        (note as NSString).draw(in: CGRect(x: margin + 12, y: yOffset, width: contentWidth - 12, height: noteBounding.height), withAttributes: noteAttrs)
                        yOffset += noteBounding.height + 8
                        
                        let quoteAttrs: [NSAttributedString.Key: Any] = [.font: quoteFont, .foregroundColor: UIColor.darkGray]
                        let quoteText = "\"\(annotation.text)\""
                        let quoteRect = CGRect(x: margin + 24, y: yOffset, width: contentWidth - 24, height: 1000)
                        let quoteBounding = (quoteText as NSString).boundingRect(with: quoteRect.size, options: .usesLineFragmentOrigin, attributes: quoteAttrs, context: nil)
                        
                        // Quote left border
                        let borderPath = UIBezierPath(rect: CGRect(x: margin + 18, y: yOffset, width: 2, height: quoteBounding.height))
                        UIColor.lightGray.withAlphaComponent(0.3).setFill()
                        borderPath.fill()
                        
                        (quoteText as NSString).draw(in: CGRect(x: margin + 24, y: yOffset, width: contentWidth - 24, height: quoteBounding.height), withAttributes: quoteAttrs)
                        yOffset += quoteBounding.height + 10
                    } else {
                        let quoteAttrs: [NSAttributedString.Key: Any] = [.font: quoteFont]
                        let quoteRect = CGRect(x: margin + 12, y: yOffset, width: contentWidth - 12, height: 1000)
                        let quoteBounding = (annotation.text as NSString).boundingRect(with: quoteRect.size, options: .usesLineFragmentOrigin, attributes: quoteAttrs, context: nil)
                        (annotation.text as NSString).draw(in: CGRect(x: margin + 12, y: yOffset, width: contentWidth - 12, height: quoteBounding.height), withAttributes: quoteAttrs)
                        yOffset += quoteBounding.height + 10
                    }
                    
                    // Color bar
                    let barColor = UIColor(annotation.color.color)
                    barColor.setFill()
                    UIBezierPath(roundedRect: CGRect(x: margin, y: startY, width: 4, height: yOffset - startY - 8), cornerRadius: 2).fill()
                    
                    // Date
                    let dateStr = dateFormatter.string(from: annotation.createdAt)
                    let dateAttrs: [NSAttributedString.Key: Any] = [.font: dateFont, .foregroundColor: UIColor.lightGray]
                    dateStr.draw(at: CGPoint(x: margin + 12, y: yOffset - 4), withAttributes: dateAttrs)
                    yOffset += 20
                }
                yOffset += 10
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
    
    // MARK: - Helpers
    
    private struct AnnotationExportGroup {
        let chapterTitle: String
        let chapterIndex: Int
        var annotations: [SDAnnotation]
    }
    
    private func groupAnnotations(
        _ annotations: [SDAnnotation],
        chapters: [Chapter],
        paragraphIndexMap: [UUID: Int]
    ) -> [AnnotationExportGroup] {
        var groups: [String: AnnotationExportGroup] = [:]
        
        for ann in annotations {
            let index = paragraphIndexMap[ann.paragraphId] ?? 0
            let chapter = chapters.last { $0.startIndex <= index }
            let title = chapter?.title ?? "Начало"
            let startIndex = chapter?.startIndex ?? 0
            
            if var group = groups[title] {
                group.annotations.append(ann)
                groups[title] = group
            } else {
                groups[title] = AnnotationExportGroup(chapterTitle: title, chapterIndex: startIndex, annotations: [ann])
            }
        }
        
        return groups.values.sorted { $0.chapterIndex < $1.chapterIndex }
    }
}
