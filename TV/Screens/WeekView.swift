import Core
import SwiftUI

struct WeekView: View {
    let source: Source<[CalendarEvent]>
    let now: Date
    private enum Card: Hashable { case today }
    @FocusState private var focused: Card?

    var body: some View {
        ZStack(alignment: .topLeading) {
            PhotoHeader(landscape: .meadow, top: 150, height: 462)
            PixelText("THIS WEEK", size: 130, glows: true).placed(x: 292, y: 64)
            Clock(now: now, note: source.note(now: now))
            if let events = source.value {
                HStack(spacing: 12) {
                    today(events.on(now)).focused($focused, equals: .today)
                    ForEach(days(events), id: \.date) { day in dayCard(day.date, day.events, day.color) }
                }
                .focusSection()
                .placed(x: 80, y: 226)
            } else {
                Message(title: source.problem ?? "Not connected", detail: "Open \(Bundle.main.appName) on your Mac to connect your calendar.").placed(x: 80, y: 276)
            }
            BackButton().placed(x: 80, y: 78)
        }
        .screen()
        .defaultFocus($focused, .today, priority: .userInitiated)
    }

    private func days(_ events: [CalendarEvent]) -> [(date: Date, events: [CalendarEvent], color: Color?)] {
        let colors = [Color.peach, .flame, .paper]
        var busy = 0
        return (1...6).map { offset in
            let date = Calendar.current.date(byAdding: .day, value: offset, to: now)!, events = events.on(date)
            defer { if !events.isEmpty { busy += 1 } }
            return (date, events, events.isEmpty ? nil : colors[busy % colors.count])
        }
    }

    private func number(_ date: Date, _ size: CGFloat) -> some View {
        PixelText("\(Calendar.current.component(.day, from: date))", size: size).padding(.top, 24)
    }

    private func today(_ events: [CalendarEvent]) -> some View {
        let left = events.filter { $0.isAllDay || $0.end > now }
        let next = left.first { !$0.isAllDay } ?? left.first
        return VStack(alignment: .leading, spacing: 0) {
            Text("Today, \(now.dayName)")
            number(now, 260)
            Spacer()
            if let next {
                Text(next.isAllDay ? "All day" : next.start.clock).font(.text(31))
                Text(next.title).font(.text(54, .medium)).tracking(-1.6).lineLimit(3)
                Group {
                    if !next.isAllDay { Text(next.start > now ? next.start.countdown(now: now) : "Until \(next.end.clock)") }
                    if left.count > 1 { Text("and \(left.count - 1) more today").opacity(0.64) }
                }
                .padding(.top, 14)
            } else {
                Text(events.isEmpty ? "Free" : "Nothing more today").font(.text(54, .medium)).tracking(-1.6)
            }
        }
        .padding(EdgeInsets(top: 34, leading: 38, bottom: 34, trailing: 38))
        .frame(width: 500, height: 794, alignment: .topLeading)
        .background(Color.blue)
        .readableCard()
    }

    private func dayCard(_ date: Date, _ events: [CalendarEvent], _ color: Color?) -> some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 0) {
                Text(date.formatted(.dateTime.weekday(.abbreviated).locale(.app)))
                number(date, 120)
            }
            Spacer(minLength: 0)
            ForEach(events.prefix(4)) { event in
                VStack(alignment: .leading, spacing: 0) {
                    Text(event.isAllDay ? "All day" : event.start.clock)
                    Text(event.title).font(.text(31, .medium)).lineLimit(events.count > 3 ? 2 : 3).minimumScaleFactor(0.8)
                }
            }
            if events.count > 4 { Text("and \(events.count - 4) more") }
            if events.isEmpty { Text("Free").opacity(0.64) }
        }
        .padding(EdgeInsets(top: 34, leading: 22, bottom: 34, trailing: 16))
        .frame(width: 198, height: 794, alignment: .topLeading)
        .background(color ?? .panel)
        .foregroundStyle(color == nil ? Color.paper : .ink)
        .readableCard()
    }
}
