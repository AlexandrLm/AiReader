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
        let margin: CGFloat = 70.0 // More generous margins
        let contentWidth = pageWidth - margin * 2
        
        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .long
        dateFormatter.timeStyle = .short
        dateFormatter.locale = Locale(identifier: "ru_RU")
        
        let grouped = groupAnnotations(annotations, chapters: chapters, paragraphIndexMap: paragraphIndexMap)
        
        // --- PREMIUM FONTS ---
        let titleFont = UIFont(name: "Palatino-Bold", size: 28) ?? UIFont.systemFont(ofSize: 28, weight: .bold)
        let authorFont = UIFont(name: "Palatino-Italic", size: 16) ?? UIFont.italicSystemFont(ofSize: 16)
        let statsFont = UIFont.systemFont(ofSize: 10, weight: .bold)
        let chapterFont = UIFont.systemFont(ofSize: 13, weight: .black)
        let noteFont = UIFont.systemFont(ofSize: 12, weight: .semibold)
        let quoteFont = UIFont(name: "Georgia-Italic", size: 11) ?? UIFont.italicSystemFont(ofSize: 11)
        let dateFont = UIFont.monospacedDigitSystemFont(ofSize: 8, weight: .medium)
        let footerFont = UIFont.systemFont(ofSize: 8, weight: .semibold)
        
        let pdfRenderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight))
        
        let data = pdfRenderer.pdfData { context in
            var pageCount = 0
            
            func startNewPage(isFirst: Bool = false) {
                context.beginPage()
                pageCount += 1
                drawFooter(pageCount)
                if !isFirst {
                    drawTopHeader(bookTitle)
                }
            }
            
            func drawFooter(_ num: Int) {
                // Page number
                let pageStr = "\(num)"
                let pAttrs: [NSAttributedString.Key: Any] = [.font: statsFont, .foregroundColor: UIColor.systemGray3]
                let pSize = (pageStr as NSString).size(withAttributes: pAttrs)
                pageStr.draw(at: CGPoint(x: (pageWidth - pSize.width) / 2, y: pageHeight - 45), withAttributes: pAttrs)
                
                // AiReader Branding
                let brandStr = "AiReader • Ваш читательский дневник"
                let bAttrs: [NSAttributedString.Key: Any] = [
                    .font: footerFont,
                    .foregroundColor: UIColor.systemGray4,
                    .kern: 1.0
                ]
                let bSize = (brandStr as NSString).size(withAttributes: bAttrs)
                brandStr.draw(at: CGPoint(x: margin, y: pageHeight - 45), withAttributes: bAttrs)
            }
            
            func drawTopHeader(_ title: String) {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 8, weight: .bold),
                    .foregroundColor: UIColor.systemGray5,
                    .kern: 0.5
                ]
                let truncatedTitle = title.count > 40 ? String(title.prefix(40)) + "..." : title
                truncatedTitle.uppercased().draw(at: CGPoint(x: margin, y: margin - 35), withAttributes: attrs)
                
                let line = UIBezierPath()
                line.move(to: CGPoint(x: margin, y: margin - 22))
                line.addLine(to: CGPoint(x: pageWidth - margin, y: margin - 22))
                UIColor.systemGray6.setStroke()
                line.lineWidth = 0.5
                line.stroke()
            }
            
            startNewPage(isFirst: true)
            var yOffset: CGFloat = margin + 40
            
            // --- LUXURY COVER SECTION ---
            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: titleFont,
                .foregroundColor: UIColor.black,
                .paragraphStyle: {
                    let s = NSMutableParagraphStyle()
                    s.alignment = .center
                    return s
                }()
            ]
            let titleRect = (bookTitle as NSString).boundingRect(with: CGSize(width: contentWidth, height: 200), options: .usesLineFragmentOrigin, attributes: titleAttrs, context: nil)
            bookTitle.draw(in: CGRect(x: margin, y: yOffset, width: contentWidth, height: titleRect.height), withAttributes: titleAttrs)
            yOffset += titleRect.height + 12
            
            let authorAttrs: [NSAttributedString.Key: Any] = [
                .font: authorFont,
                .foregroundColor: UIColor.systemGray,
                .paragraphStyle: {
                    let s = NSMutableParagraphStyle()
                    s.alignment = .center
                    return s
                }()
            ]
            bookAuthor.draw(in: CGRect(x: margin, y: yOffset, width: contentWidth, height: 25), withAttributes: authorAttrs)
            yOffset += 45
            
            // Stats summary chip
            let notesCount = annotations.filter { $0.type == .note }.count
            let highlightsCount = annotations.filter { $0.type == .highlight }.count
            let statsStr = "\(notesCount) ЗАМЕТОК • \(highlightsCount) ВЫДЕЛЕНИЙ".uppercased()
            let sAttrs: [NSAttributedString.Key: Any] = [
                .font: statsFont,
                .foregroundColor: UIColor.white,
                .kern: 1.5
            ]
            let sSize = (statsStr as NSString).size(withAttributes: sAttrs)
            let chipRect = CGRect(x: (pageWidth - sSize.width - 30) / 2, y: yOffset, width: sSize.width + 30, height: 24)
            UIColor.black.setFill()
            UIBezierPath(roundedRect: chipRect, cornerRadius: 12).fill()
            statsStr.draw(at: CGPoint(x: chipRect.midX - sSize.width / 2, y: chipRect.midY - sSize.height / 2), withAttributes: sAttrs)
            yOffset += 60
            
            // --- MAIN CONTENT ---
            for group in grouped {
                // Ensure room for Chapter Header + at least one card
                if yOffset > pageHeight - 150 {
                    startNewPage()
                    yOffset = margin + 20
                }
                
                // Chapter Section
                let chapStr = group.chapterTitle.uppercased()
                let chapAttrs: [NSAttributedString.Key: Any] = [
                    .font: chapterFont,
                    .foregroundColor: UIColor.black,
                    .kern: 2.0
                ]
                chapStr.draw(at: CGPoint(x: margin, y: yOffset), withAttributes: chapAttrs)
                
                let separator = UIBezierPath()
                separator.move(to: CGPoint(x: margin, y: yOffset + 20))
                separator.addLine(to: CGPoint(x: margin + 40, y: yOffset + 20))
                UIColor.black.setStroke()
                separator.lineWidth = 3
                separator.stroke()
                
                yOffset += 50
                
                for ann in group.annotations {
                    let annColor = UIColor(ann.color.color)
                    let noteText = ann.note ?? ""
                    let hasNote = !noteText.isEmpty
                    let quoteText = hasNote ? "«\(ann.text)»" : ann.text
                    
                    let nAttrs: [NSAttributedString.Key: Any] = [.font: noteFont, .foregroundColor: UIColor.black]
                    let qAttrs: [NSAttributedString.Key: Any] = [.font: quoteFont, .foregroundColor: UIColor.darkGray]
                    
                    let nRect = (noteText as NSString).boundingRect(with: CGSize(width: contentWidth - 30, height: 1000), options: .usesLineFragmentOrigin, attributes: nAttrs, context: nil)
                    let qRect = (quoteText as NSString).boundingRect(with: CGSize(width: contentWidth - 30, height: 1000), options: .usesLineFragmentOrigin, attributes: qAttrs, context: nil)
                    
                    let itemHeight = (hasNote ? nRect.height + 10 : 0) + qRect.height + 45
                    
                    if yOffset + itemHeight > pageHeight - 80 {
                        startNewPage()
                        yOffset = margin + 20
                    }
                    
                    let cardStartY = yOffset
                    
                    // Side accent bar
                    let barRect = CGRect(x: margin, y: yOffset, width: 3, height: itemHeight - 20)
                    annColor.setFill()
                    UIBezierPath(rect: barRect).fill()
                    
                    yOffset += 5
                    
                    if hasNote {
                        (noteText as NSString).draw(in: CGRect(x: margin + 18, y: yOffset, width: contentWidth - 30, height: nRect.height), withAttributes: nAttrs)
                        yOffset += nRect.height + 10
                    }
                    
                    (quoteText as NSString).draw(in: CGRect(x: margin + 18, y: yOffset, width: contentWidth - 30, height: qRect.height), withAttributes: qAttrs)
                    yOffset += qRect.height + 12
                    
                    // Date & Type Info
                    let typeStr = ann.type == .note ? "ЗАМЕТКА" : "ВЫДЕЛЕНИЕ"
                    let dateStr = "\(typeStr) • \(dateFormatter.string(from: ann.createdAt).uppercased())"
                    let dAttrs: [NSAttributedString.Key: Any] = [
                        .font: dateFont,
                        .foregroundColor: UIColor.systemGray2,
                        .kern: 0.5
                    ]
                    dateStr.draw(at: CGPoint(x: margin + 18, y: yOffset), withAttributes: dAttrs)
                    
                    yOffset = cardStartY + itemHeight
                }
                yOffset += 20
            }
        }
        
        let safeTitle = bookTitle.components(separatedBy: CharacterSet.alphanumerics.inverted).joined(separator: " ")
        let fileName = "AiReader — \(safeTitle).pdf"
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
