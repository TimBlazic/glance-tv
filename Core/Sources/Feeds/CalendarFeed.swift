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

    /// All calendars, with those that were switched off. Birthdays are left out.
    public func calendars(off: Set<SharedCalendar.ID> = []) -> [SharedCalendar] {
        let all = store.calendars(for: .event).filter { $0.type != .birthday }
        // Two accounts may have the same name.
        var names: [String: String] = [:]
        for source in all.compactMap(\.source).sorted(by: { ($0.title, $0.sourceIdentifier) < ($1.title, $1.sourceIdentifier) }) where names[source.sourceIdentifier] == nil {
            let title = Self.name(of: source), count = names.values.count { $0 == title || $0.hasPrefix("\(title) ") }
            names[source.sourceIdentifier] = count == 0 ? title : "\(title) \(count + 1)"
        }
        return all.map { calendar in
            SharedCalendar(
                id: calendar.calendarIdentifier, name: calendar.title, account: calendar.source.flatMap { names[$0.sourceIdentifier] } ?? "Other",
                color: Self.color(calendar.cgColor), isOn: !off.contains(calendar.calendarIdentifier)
            )
        }
        .sorted { ($0.account.lowercased(), $0.name.lowercased(), $0.id) < ($1.account.lowercased(), $1.name.lowercased(), $1.id) }
    }

    /// The events of the calendars that are on, with the names they have in the list.
    public func read(_ calendars: [SharedCalendar], now: Date = .now, calendar: Calendar = .current) -> [CalendarEvent] {
        let names = Dictionary(uniqueKeysWithValues: calendars.filter(\.isOn).map { ($0.id, $0.name) })
        let chosen = store.calendars(for: .event).filter { names[$0.calendarIdentifier] != nil }
        // For EventKit an empty list means all calendars.
        guard !chosen.isEmpty else { return [] }
        let today = calendar.startOfDay(for: now), days = CalendarDays.range
        let start = calendar.date(byAdding: .day, value: days.lowerBound, to: today)!, end = calendar.date(byAdding: .day, value: days.upperBound + 1, to: today)!
        let found = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: chosen))
            .filter { event in event.status != .canceled && event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } != true }
            .map { event in
                FoundEvent(
                    event: CalendarEvent(
                        // Every repeat of an event has the same identifier.
                        id: "\(event.eventIdentifier ?? "") \(event.startDate.timeIntervalSince1970)",
                        title: event.title ?? "Busy", start: event.startDate, end: event.endDate, isAllDay: event.isAllDay,
                        origin: Self.origin(type: event.calendar.source.sourceType, account: event.calendar.source.title),
                        place: Self.lines(event.location, limit: 2).map { $0.replacing("\n", with: ", ") }, calendar: names[event.calendar.calendarIdentifier],
                        notes: Self.lines(event.notes, limit: 4)
                    ),
                    shared: event.calendarItemExternalIdentifier, calendar: event.calendar.calendarIdentifier
                )
            }
        return Array(FoundEvent.merged(found).prefix(1_000))
    }

    private static func name(of source: EKSource) -> String {
        source.title.isEmpty || source.title == "Default" ? "On My Mac" : source.title
    }

    nonisolated static func color(_ color: CGColor?) -> Int {
        guard let parts = color?.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil)?.components, parts.count >= 3 else { return 0x8E8E93 }
        return parts.prefix(3).reduce(0) { $0 << 8 | Int((min(max($1, 0), 1) * 255).rounded()) }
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
