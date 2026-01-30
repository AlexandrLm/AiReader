import SwiftUI
import SwiftData

@MainActor
struct ReadingChronicleView: View {
    @Query(sort: \SDReadingEvent.date, order: .reverse) private var events: [SDReadingEvent]
    @Query private var quotes: [SDSavedQuote]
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
                        ChronicleItem(event: event, quote: findQuoteForEvent(event))
                    }
                }
                .padding(.vertical)
            }
        }
    }
    
    private func findQuoteForEvent(_ event: SDReadingEvent) -> SDSavedQuote? {
        // Simple logic: find a quote from the same book created on the same day
        let calendar = Calendar.current
        return quotes.first { quote in
            quote.bookId == event.bookId && calendar.isDate(quote.date, inSameDayAs: event.date)
        }
    }
}

struct ChronicleItem: View {
    let event: SDReadingEvent
    let quote: SDSavedQuote?
    
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            // Timeline Line and Icon
            VStack(spacing: 0) {
                Circle()
                    .fill(eventColor.gradient)
                    .frame(width: 12, height: 12)
                    .padding(.top, 24)
                
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [eventColor.opacity(0.5), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 2)
            }
            .frame(width: 12)
            
            // Content Card
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(eventTitle)
                            .font(.subheadline)
                            .fontWeight(.bold)
                            .foregroundStyle(.primary)
                        
                        Text(event.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    
                    Spacer()
                    
                    Image(systemName: eventIcon)
                        .font(.system(size: 14))
                        .foregroundStyle(eventColor)
                        .padding(8)
                        .background(eventColor.opacity(0.1))
                        .clipShape(Circle())
                }
                
                VStack(alignment: .leading, spacing: 8) {
                    Text(event.bookTitle)
                        .font(.system(.footnote, design: .serif))
                        .fontWeight(.bold)
                    
                    if let quote = quote {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Цитата дня:")
                                .font(.caption2)
                                .fontWeight(.bold)
                                .foregroundStyle(.secondary)
                                .textCase(.uppercase)
                            
                            Text("\"\(quote.text)\"")
                                .font(.system(.caption, design: .serif))
                                .italic()
                                .lineLimit(3)
                                .foregroundStyle(.primary.opacity(0.8))
                        }
                        .padding(10)
                        .background(Color.primary.opacity(0.03))
                        .cornerRadius(12)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .liquidGlass(cornerRadius: 16)
            }
            .padding(.bottom, 24)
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
        case "added": return "plus.book"
        case "progress50": return "percent"
        case "finished": return "medal"
        default: return "book"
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
