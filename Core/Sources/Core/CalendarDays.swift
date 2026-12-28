import Foundation

public enum CalendarDays {
    /// How many days before and after today the Mac sends.
    public static let range = -14...60
}

extension CalendarEvent {
    public enum Span: Equatable, Sendable {
        case allDay
        /// Nil when the event began on an earlier day, or goes on into a later one.
        case hours(from: Date?, to: Date?)
    }

    /// The part of the event that falls on that day.
    public func span(on day: Date, calendar: Calendar = .current) -> Span {
        let start = calendar.startOfDay(for: day), end = calendar.date(byAdding: .day, value: 1, to: start)!
        if isAllDay || (self.start <= start && self.end >= end) { return .allDay }
        return .hours(from: self.start < start ? nil : self.start, to: self.end > end ? nil : self.end)
    }
}

extension [CalendarEvent] {
    public func thisWeek(now: Date, calendar: Calendar = .current) -> [CalendarEvent] {
        let today = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 7, to: today)!
        return filter { $0.start < end && ($0.isAllDay ? $0.end > today : $0.end > now) }.sorted { $0.start < $1.start }
    }

    /// Events that touch the day, also the ones that began before it. Those of the whole day come first.
    public func on(_ day: Date, calendar: Calendar = .current) -> [CalendarEvent] {
        let start = calendar.startOfDay(for: day), end = calendar.date(byAdding: .day, value: 1, to: start)!
        func order(_ event: CalendarEvent) -> (Int, Date) { (event.span(on: day, calendar: calendar) == .allDay ? 0 : 1, event.start) }
        return filter { $0.start < end && ($0.end > start || $0.start == start) }.sorted { order($0) < order($1) }
    }
}
