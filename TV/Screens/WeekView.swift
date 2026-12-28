import Core
import SwiftUI

/// Seven days in a row. Going past the last or the first one moves the row by a day.
struct WeekView: View {
    let source: Source<[CalendarEvent]>
    var calendars: [SharedCalendar] = []
    let now: Date
    /// The first day shown, counted from today.
    @State var first = 0
    /// The day whose details are open.
    @State var opened: Date?
    @State var showsCalendars = false
    private enum Place: Hashable { case day(Date), calendars }
    @FocusState private var focused: Place?

    var body: some View {
        ZStack(alignment: .topLeading) {
            PhotoHeader(landscape: .proserpina, top: 60, height: 462)
            PixelText(title, size: 130, glows: true).placed(x: 292, y: 64, width: 1130)
            Clock(now: now, note: source.note(now: now))
            if source.value != nil, calendars.isAllOff {
                VStack(alignment: .leading, spacing: 34) {
                    Message(title: "No calendars selected", detail: "Turn on at least one to see your events.")
                    Button("Choose calendars") { showsCalendars = true }
                        .buttonStyle(PillButtonStyle(color: .paper.opacity(0.16)))
                        .focused($focused, equals: .calendars)
                }
                .acrossTheScreen()
                .placed(x: 80, y: 276)
            } else if let events = source.value {
                row(events)
                HStack(spacing: 14) {
                    if !(first...first + 6).contains(0) { Button("Today") { showToday() } }
                    if !calendars.isEmpty { Button("Calendars") { showsCalendars = true }.focused($focused, equals: .calendars) }
                }
                .buttonStyle(PillButtonStyle(height: 56, color: .paper.opacity(0.16)))
                .acrossTheScreen(alignment: .trailing)
                .placed(x: 80, y: 162)
            } else {
                Message(title: source.problem ?? "Not connected", detail: "Open \(Bundle.main.appName) on your Mac to connect your calendar.").placed(x: 80, y: 276)
            }
            BackButton().acrossTheScreen().placed(x: 80, y: 78)
        }
        .disabled(opened != nil || showsCalendars)
        .frame(width: 1920, height: 1080, alignment: .topLeading)
        .overlay { Color.ink.opacity(opened == nil && !showsCalendars ? 0 : 0.5) }
        .overlay(alignment: .trailing) {
            if let opened {
                DayDrawer(day: opened, events: source.value?.on(opened) ?? [], now: now) { close() }
            } else if showsCalendars {
                CalendarsDrawer(calendars: calendars) {
                    showsCalendars = false
                    Task { focused = .calendars }
                }
            }
        }
        .screen()
        .animation(.easeOut(duration: 0.25), value: opened)
        .animation(.easeOut(duration: 0.25), value: showsCalendars)
        .defaultFocus($focused, calendars.isAllOff ? .calendars : .day(day(first)), priority: .userInitiated)
        .onChange(of: focused) { if case .day(let date) = focused { show(date) } }
    }

    private var title: String {
        if first == 0 { return "THIS WEEK" }
        let from = day(first), to = day(first + 6)
        let isOneMonth = Calendar.current.isDate(from, equalTo: to, toGranularity: .month)
        func text(_ date: Date, _ hasMonth: Bool) -> String { date.formatted(hasMonth ? .dateTime.day().month(isOneMonth ? .wide : .abbreviated).locale(.app) : .dateTime.day().locale(.app)) }
        return "\(text(from, !isOneMonth)) TO \(text(to, true))".uppercased()
    }

    private func day(_ offset: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: Calendar.current.startOfDay(for: now))!
    }

    private func offset(_ date: Date) -> Int { Calendar.current.dateComponents([.day], from: day(0), to: date).day ?? 0 }

    private func show(_ date: Date) {
        let offset = offset(date)
        let new = offset < first ? offset : max(first, offset - 6)
        if new != first { withAnimation(.easeOut(duration: 0.25)) { first = new } }
    }

    private func showToday() {
        withAnimation(.easeOut(duration: 0.25)) { first = 0 }
        Task { focused = .day(day(0)) }
    }

    private func close() {
        let place = opened.map(Place.day)
        opened = nil
        // The row takes focus again only after it is enabled.
        Task { focused = place }
    }

    /// The days next to the row are there but not seen, so that the remote has somewhere to go.
    private func row(_ events: [CalendarEvent]) -> some View {
        HStack(spacing: 12) {
            ForEach((first - 1...first + 7).map { $0 }, id: \.self) { offset in
                let date = day(offset), isShown = (first...first + 6).contains(offset)
                if CalendarDays.range.contains(offset) {
                    Button { opened = date } label: { card(date, events.on(date), isBig: offset == first) }
                        .buttonStyle(CardButtonStyle(scale: 1))
                        .focused($focused, equals: .day(date))
                        .zIndex(focused == .day(date) ? 1 : 0)
                        .opacity(isShown ? 1 : 0.012)
                        .accessibilityLabel(label(date, events.on(date)))
                        .id(date)
                } else {
                    Color.clear.frame(width: 198, height: 794)
                }
            }
        }
        .fixedSize()
        .padding(.leading, -210)
        .frame(width: 1760, alignment: .leading)
        .focusSection()
        .placed(x: 80, y: 226)
    }

    private func label(_ date: Date, _ events: [CalendarEvent]) -> String {
        "\(offset(date) == 0 ? "Today, " : "")\(date.fullDay), \(events.isEmpty ? "free" : events.map(\.title).joined(separator: ", "))"
    }

    @ViewBuilder private func card(_ date: Date, _ events: [CalendarEvent], isBig: Bool) -> some View {
        // Always the same color for a day, wherever in the row it is.
        let number = Calendar.current.ordinality(of: .day, in: .era, for: date) ?? 0
        let color: Color? = offset(date) == 0 ? .blue : events.isEmpty ? nil : [Color.peach, .flame, .paper][number % 3]
        Group {
            if isBig { bigCard(date, events) } else { smallCard(date, events) }
        }
        .background(color ?? .panel)
        .foregroundStyle(color == nil || color == .blue ? Color.paper : .ink)
    }

    private func number(_ date: Date, _ size: CGFloat) -> some View {
        PixelText("\(Calendar.current.component(.day, from: date))", size: size).padding(.top, 24)
    }

    private func bigCard(_ date: Date, _ events: [CalendarEvent]) -> some View {
        let isToday = offset(date) == 0
        let left = isToday ? events.filter { $0.isAllDay || $0.end > now } : events
        let next = left.first { $0.span(on: date) != .allDay } ?? left.first
        return VStack(alignment: .leading, spacing: 0) {
            Text(isToday ? "Today, \(date.dayName)" : date.dayName)
            number(date, 260)
            Spacer()
            if let next {
                Text(next.time(on: date)).font(.text(31))
                Text(next.title).font(.text(54, .medium)).tracking(-1.6).lineLimit(3)
                Group {
                    if isToday, next.span(on: date) != .allDay { Text(next.start > now ? next.start.countdown(now: now) : "Until \(next.end.clock)") }
                    if left.count > 1 { Text("and \(left.count - 1) more\(isToday ? " today" : "")").opacity(0.64) }
                }
                .padding(.top, 14)
            } else {
                Text(events.isEmpty ? "Free" : "Nothing more today").font(.text(54, .medium)).tracking(-1.6)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(EdgeInsets(top: 34, leading: 38, bottom: 34, trailing: 38))
        .frame(width: 500, height: 794, alignment: .topLeading)
    }

    private func smallCard(_ date: Date, _ events: [CalendarEvent]) -> some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 0) {
                Text(date.dayLabel(now: now))
                number(date, 120)
            }
            Spacer(minLength: 0)
            ForEach(events.prefix(4)) { event in
                VStack(alignment: .leading, spacing: 0) {
                    Text(event.time(on: date))
                    Text(event.title).font(.text(31, .medium)).lineLimit(events.count > 3 ? 2 : 3).minimumScaleFactor(0.8)
                }
            }
            if events.count > 4 { Text("and \(events.count - 4) more") }
            if events.isEmpty { Text("Free").opacity(0.64) }
        }
        .multilineTextAlignment(.leading)
        .padding(EdgeInsets(top: 34, leading: 22, bottom: 34, trailing: 16))
        .frame(width: 198, height: 794, alignment: .topLeading)
    }
}

private struct DayDrawer: View {
    let day: Date
    let events: [CalendarEvent]
    let now: Date
    let close: () -> Void
    private enum Item: Hashable { case close, event(String) }
    @FocusState private var focused: Item?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button("Close", action: close)
                .buttonStyle(PillButtonStyle(height: 56, color: .paper.opacity(0.16)))
                .focused($focused, equals: .close)
                .frame(maxWidth: .infinity, alignment: .leading)
                .focusSection()
            Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(.app))).font(.text(54, .medium)).tracking(-1.6).padding(.top, 34)
            Text(events.isEmpty ? "Nothing planned" : events.count == 1 ? "1 event" : "\(events.count) events").opacity(0.64).padding(.top, 4)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(events) { event in
                        row(event)
                            .padding(.horizontal, 26).padding(.vertical, 20)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.paper.opacity(focused == .event(event.id) ? 0.16 : 0.06), in: .rect(cornerRadius: 16))
                            .accessibilityElement(children: .combine)
                            .focusable()
                            .focused($focused, equals: .event(event.id))
                    }
                }
                .padding(.bottom, 60)
            }
            .scrollIndicators(.hidden)
            .padding(.top, 34)
        }
        .drawer(close: close)
        // Focus stays on the day below unless it is moved.
        .task { focused = events.first.map { .event($0.id) } ?? .close }
    }

    private func row(_ event: CalendarEvent) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(event.hours(on: day))
            Text(event.title).font(.text(36, .medium)).lineLimit(3)
            if let place = event.place { Text(place).lineLimit(2) }
            if let calendar = event.calendar { Text(calendar).lineLimit(1).opacity(0.64) }
            if let notes = event.notes { Text(notes).lineLimit(4).opacity(0.64).padding(.top, 8) }
        }
    }
}
