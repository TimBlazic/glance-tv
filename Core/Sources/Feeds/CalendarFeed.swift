import Core
import EventKit

/// The calendars in macOS Calendar, which include the Google accounts that were added there.
@MainActor public final class CalendarFeed {
    private let store = EKEventStore()

    public init() {}

    public var isAllowed: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }
    public var isRefused: Bool { [.denied, .restricted, .writeOnly].contains(EKEventStore.authorizationStatus(for: .event)) }

    /// Shows the system's question the first time.
    public func ask() async -> Bool { (try? await store.requestFullAccessToEvents()) ?? false }

    /// Asks macOS to get new events from the accounts.
    public func refresh() { store.refreshSourcesIfNecessary() }

    public func read(now: Date = .now, calendar: Calendar = .current) -> [CalendarEvent] {
        let today = calendar.startOfDay(for: now), days = CalendarDays.range
        let start = calendar.date(byAdding: .day, value: days.lowerBound, to: today)!, end = calendar.date(byAdding: .day, value: days.upperBound + 1, to: today)!
        return store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
            .filter { event in
                event.status != .canceled && event.calendar.type != .birthday
                    && event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } != true
            }
            .map { event in
                CalendarEvent(
                    // Every repeat of an event has the same identifier.
                    id: "\(event.eventIdentifier ?? "") \(event.startDate.timeIntervalSince1970)",
                    title: event.title ?? "Busy", start: event.startDate, end: event.endDate, isAllDay: event.isAllDay,
                    origin: Self.origin(type: event.calendar.source.sourceType, account: event.calendar.source.title),
                    place: Self.lines(event.location, limit: 2).map { $0.replacing("\n", with: ", ") }, calendar: event.calendar.title, notes: Self.lines(event.notes, limit: 4)
                )
            }
            .sorted { ($0.start, $0.title) < ($1.start, $1.title) }
            .prefix(1_000).map(\.self)
    }

    /// The first lines without links. Google sends notes as HTML.
    nonisolated static func lines(_ text: String?, limit: Int) -> String? {
        guard let text else { return nil }
        let plain = text.replacing(/<\/?(br|p|div|li|ul|ol)\b[^>]*>/.ignoresCase(), with: "\n").replacing(/<[^>]+>/, with: "")
            .replacing("&nbsp;", with: " ").replacing("&lt;", with: "<").replacing("&gt;", with: ">").replacing("&quot;", with: "\"").replacing("&#39;", with: "'").replacing("&amp;", with: "&")
        let lines = plain.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.contains("://") && !$0.lowercased().contains("www.") && $0.contains { $0.isLetter || $0.isNumber } }
        return lines.isEmpty ? nil : String(lines.prefix(limit).joined(separator: "\n").prefix(300))
    }

    nonisolated static func origin(type: EKSourceType, account: String) -> CalendarEvent.Origin {
        let account = account.lowercased()
        if account.contains("google") || account.contains("gmail") { return .google }
        if type == .local || type == .mobileMe || account == "icloud" { return .apple }
        return .other
    }
}
