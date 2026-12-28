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
        let start = calendar.startOfDay(for: now), end = calendar.date(byAdding: .day, value: 7, to: start)!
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
                    origin: Self.origin(type: event.calendar.source.sourceType, account: event.calendar.source.title)
                )
            }
            .sorted { ($0.start, $0.title) < ($1.start, $1.title) }
            .prefix(100).map(\.self)
    }

    nonisolated static func origin(type: EKSourceType, account: String) -> CalendarEvent.Origin {
        let account = account.lowercased()
        if account.contains("google") || account.contains("gmail") { return .google }
        if type == .local || type == .mobileMe || account == "icloud" { return .apple }
        return .other
    }
}
