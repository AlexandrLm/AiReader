import SwiftUI
import SwiftData

@MainActor
struct ReadingChronicleView: View {
    @Query(sort: \SDReadingEvent.date, order: .reverse) private var events: [SDReadingEvent]
    @Query private var quotes: [SDSavedQuote]
    @Query private var books: [SDBook]
    @Environment(\.modelContext) private var modelContext
    
    var body: some View {
        ScrollView {
            if events.isEmpty {
                VStack(spacing: 20) {
                    Spacer().frame(height: 100)
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 60))
                        .foregroundStyle(.secondary.opacity(0.5))
                    Text("Ваша летопись пока пуста")
                        .font(.headline)
                    Text("Продолжайте читать, чтобы здесь появились важные моменты")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                .frame(maxWidth: .infinity)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(events) { event in
                        ChronicleItem(
                            event: event,
                            quote: findQuoteForEvent(event),
                            book: findBookForEvent(event)
                        )
                    }
                }
                .padding(.vertical)
            }
        }
    }
    
    private func findQuoteForEvent(_ event: SDReadingEvent) -> SDSavedQuote? {
        let calendar = Calendar.current
        return quotes.first { quote in
            quote.bookId == event.bookId && calendar.isDate(quote.date, inSameDayAs: event.date)
        }
    }
    
    private func findBookForEvent(_ event: SDReadingEvent) -> SDBook? {
        books.first { $0.id == event.bookId }
    }
}

struct ChronicleItem: View {
    let event: SDReadingEvent
    let quote: SDSavedQuote?
    let book: SDBook?
    
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            // Compact Timeline
            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(eventColor.opacity(0.15))
                        .frame(width: 20, height: 20)
                    
                    Circle()
                        .fill(eventColor.gradient)
                        .frame(width: 8, height: 8)
                        .shadow(color: eventColor.opacity(0.4), radius: 3)
                }
                .padding(.top, 8)
                
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [eventColor.opacity(0.5), eventColor.opacity(0.1), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 1.5)
            }
            .frame(width: 20)
            
            // Compact Card
            VStack(alignment: .leading, spacing: 8) {
                // Event Header
                HStack(alignment: .center, spacing: 6) {
                    Image(systemName: eventIcon)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(eventColor)
                        .padding(6)
                        .background(eventColor.opacity(0.1))
                        .clipShape(Circle())
                    
                    Text(eventTitle)
                        .font(.system(.caption, design: .rounded))
                        .fontWeight(.bold)
                        .foregroundStyle(.primary)
                    
                    Spacer()
                    
                    Text(event.date.formatted(date: .abbreviated, time: .shortened))
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
                
                // Book Info Area (Compact)
                HStack(alignment: .top, spacing: 10) {
                    if let book = book {
                        BookCoverView(book: book.domainModel, size: CGSize(width: 48, height: 72))
                            .cornerRadius(6)
                            .shadow(color: .black.opacity(0.08), radius: 4, x: 0, y: 2)
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color.primary.opacity(0.05))
                                .frame(width: 48, height: 72)
                            
                            Image(systemName: "book.closed")
                                .font(.system(size: 14))
                                .foregroundStyle(.secondary.opacity(0.3))
                        }
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(event.bookTitle)
                                .font(.system(size: 13, weight: .bold, design: .serif))
                                .lineLimit(2)
                            
                            Text(event.author)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        
                        if let quote = quote {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\"\(quote.text)\"")
                                    .font(.system(size: 11, design: .serif))
                                    .italic()
                                    .lineLimit(2)
                                    .foregroundStyle(.primary.opacity(0.85))
                                    .padding(6)
                                    .background(eventColor.opacity(0.05))
                                    .cornerRadius(8)
                            }
                            .padding(.top, 2)
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .liquidGlass(cornerRadius: 14)
            }
            .padding(.bottom, 16)
        }
        .padding(.horizontal)
    }
    
    private var eventTitle: String {
        switch event.typeRaw {
        case "added": return "Книга добавлена"
        case "progress50": return "Прочитано на 50%"
        case "finished": return "Книга завершена"
        default: return "Событие чтения"
        }
    }
    
    private var eventIcon: String {
        switch event.typeRaw {
        case "added": return "book.badge.plus"
        case "progress50": return "percent"
        case "finished": return "medal.fill"
        default: return "book.fill"
        }
    }
    
    private var eventColor: Color {
        switch event.typeRaw {
        case "added": return .blue
        case "progress50": return .orange
        case "finished": return .green
        default: return .blue
        }
    }
}
