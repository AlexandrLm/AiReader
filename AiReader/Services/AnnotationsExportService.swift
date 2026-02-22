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
        let margin: CGFloat = 60.0
        let contentWidth = pageWidth - margin * 2
        
        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .medium
        dateFormatter.timeStyle = .short
        dateFormatter.locale = Locale(identifier: "ru_RU")
        
        // Grouping logic
        let grouped = groupAnnotations(annotations, chapters: chapters, paragraphIndexMap: paragraphIndexMap)
        
        // Fonts
        let headerFont = UIFont.systemFont(ofSize: 26, weight: .black)
        let authorFont = UIFont.systemFont(ofSize: 14, weight: .medium)
        let chapterFont = UIFont.systemFont(ofSize: 12, weight: .bold)
        let noteFont = UIFont.systemFont(ofSize: 12, weight: .bold)
        let quoteFont = UIFont(name: "Georgia-Italic", size: 11) ?? UIFont.italicSystemFont(ofSize: 11)
        let dateFont = UIFont.monospacedDigitSystemFont(ofSize: 8, weight: .medium)
        let pageNumFont = UIFont.systemFont(ofSize: 9, weight: .regular)
        
        let pdfRenderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight))
        
        let data = pdfRenderer.pdfData { context in
            var pageCount = 0
            
            func startNewPage() {
                context.beginPage()
                pageCount += 1
                drawPageNumber(pageCount)
            }
            
            func drawPageNumber(_ num: Int) {
                let pageStr = "Страница \(num)"
                let attrs: [NSAttributedString.Key: Any] = [.font: pageNumFont, .foregroundColor: UIColor.lightGray]
                let size = (pageStr as NSString).size(withAttributes: attrs)
                pageStr.draw(at: CGPoint(x: (pageWidth - size.width) / 2, y: pageHeight - 40), withAttributes: attrs)
            }
            
            startNewPage()
            var yOffset: CGFloat = margin + 20
            
            // --- HEADER ---
            let titleAttrs: [NSAttributedString.Key: Any] = [.font: headerFont, .foregroundColor: UIColor.black]
            let titleRect = (bookTitle as NSString).boundingRect(with: CGSize(width: contentWidth, height: 200), options: .usesLineFragmentOrigin, attributes: titleAttrs, context: nil)
            bookTitle.draw(in: CGRect(x: margin, y: yOffset, width: contentWidth, height: titleRect.height), withAttributes: titleAttrs)
            yOffset += titleRect.height + 6
            
            let authorAttrs: [NSAttributedString.Key: Any] = [.font: authorFont, .foregroundColor: UIColor.systemGray]
            bookAuthor.draw(at: CGPoint(x: margin, y: yOffset), withAttributes: authorAttrs)
            
            yOffset += 30
            let linePath = UIBezierPath()
            linePath.move(to: CGPoint(x: margin, y: yOffset))
            linePath.addLine(to: CGPoint(x: pageWidth - margin, y: yOffset))
            UIColor.systemGray6.setStroke()
            linePath.lineWidth = 1
            linePath.stroke()
            
            yOffset += 40
            
            // --- CONTENT ---
            for group in grouped {
                // Chapter Separator
                if yOffset > pageHeight - 120 {
                    startNewPage()
                    yOffset = margin
                }
                
                // Chapter Label
                let chapStr = group.chapterTitle.uppercased()
                let chapAttrs: [NSAttributedString.Key: Any] = [
                    .font: chapterFont,
                    .foregroundColor: UIColor.systemGray,
                    .kern: 1.2
                ]
                chapStr.draw(at: CGPoint(x: margin, y: yOffset), withAttributes: chapAttrs)
                
                let underline = UIBezierPath()
                underline.move(to: CGPoint(x: margin, y: yOffset + 18))
                underline.addLine(to: CGPoint(x: margin + 30, y: yOffset + 18))
                UIColor.systemGray4.setStroke()
                underline.lineWidth = 2
                underline.stroke()
                
                yOffset += 45
                
                for ann in group.annotations {
                    let annColor = UIColor(ann.color.color)
                    
                    // Calculate heights
                    let noteText = ann.note ?? ""
                    let hasNote = !noteText.isEmpty
                    let quoteText = hasNote ? "«\(ann.text)»" : ann.text
                    
                    let noteAttrs: [NSAttributedString.Key: Any] = [.font: noteFont, .foregroundColor: UIColor.black]
                    let quoteAttrs: [NSAttributedString.Key: Any] = [.font: quoteFont, .foregroundColor: UIColor.darkGray]
                    
                    let noteRect = (noteText as NSString).boundingRect(with: CGSize(width: contentWidth - 24, height: 1000), options: .usesLineFragmentOrigin, attributes: noteAttrs, context: nil)
                    let quoteRect = (quoteText as NSString).boundingRect(with: CGSize(width: contentWidth - 24, height: 1000), options: .usesLineFragmentOrigin, attributes: quoteAttrs, context: nil)
                    
                    let itemHeight = (hasNote ? noteRect.height + 8 : 0) + quoteRect.height + 40 // + padding
                    
                    if yOffset + itemHeight > pageHeight - 80 {
                        startNewPage()
                        yOffset = margin
                    }
                    
                    let startY = yOffset
                    
                    // Background & Border
                    let bgRect = CGRect(x: margin, y: yOffset, width: contentWidth, height: itemHeight - 15)
                    let path = UIBezierPath(roundedRect: bgRect, cornerRadius: 8)
                    annColor.withAlphaComponent(0.04).setFill()
                    path.fill()
                    
                    // Side bar
                    let barRect = CGRect(x: margin, y: yOffset + 8, width: 4, height: bgRect.height - 16)
                    UIBezierPath(roundedRect: barRect, cornerRadius: 2).fill(with: .normal, alpha: 1.0)
                    annColor.setFill()
                    UIBezierPath(roundedRect: barRect, cornerRadius: 2).fill()
                    
                    yOffset += 12
                    
                    if hasNote {
                        (noteText as NSString).draw(in: CGRect(x: margin + 14, y: yOffset, width: contentWidth - 24, height: noteRect.height), withAttributes: noteAttrs)
                        yOffset += noteRect.height + 8
                    }
                    
                    (quoteText as NSString).draw(in: CGRect(x: margin + 14, y: yOffset, width: contentWidth - 24, height: quoteRect.height), withAttributes: quoteAttrs)
                    yOffset += quoteRect.height + 10
                    
                    // Date
                    let dateStr = dateFormatter.string(from: ann.createdAt).uppercased()
                    let dAttrs: [NSAttributedString.Key: Any] = [.font: dateFont, .foregroundColor: UIColor.systemGray2]
                    dateStr.draw(at: CGPoint(x: margin + 14, y: yOffset), withAttributes: dAttrs)
                    
                    yOffset = startY + itemHeight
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
