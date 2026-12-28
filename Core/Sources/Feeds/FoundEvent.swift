import Core
import Foundation

/// An event with what tells it apart from the same event in another calendar.
struct FoundEvent {
    var event: CalendarEvent
    /// The same in every account that has the event.
    var shared: String?
    var calendar: String

    private struct Time: Hashable {
        let start: Date, end: Date, isAllDay: Bool
    }

    private func isSame(as other: FoundEvent) -> Bool {
        if let shared, !shared.isEmpty, shared == other.shared { return true }
        func plain(_ title: String) -> String { title.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        return plain(event.title) == plain(other.event.title)
    }

    /// Shows an event once when more calendars have it at exactly the same time.
    static func merged(_ found: [FoundEvent]) -> [CalendarEvent] {
        var groups: [Time: [[FoundEvent]]] = [:]
        // Always in the same order, so that an event keeps its identifier.
        for item in found.sorted(by: { ($0.calendar, $0.event.id) < ($1.calendar, $1.event.id) }) {
            let time = Time(start: item.event.start, end: item.event.end, isAllDay: item.event.isAllDay)
            // Two alike events in one calendar were put there on purpose.
            if let index = groups[time]?.firstIndex(where: { group in group.contains { $0.isSame(as: item) } && !group.contains { $0.calendar == item.calendar } }) {
                groups[time]![index].append(item)
            } else {
                groups[time, default: []].append([item])
            }
        }
        return groups.values.joined().map { group in
            var event = group[0].event
            event.place = group.lazy.compactMap(\.event.place).first
            event.notes = group.lazy.compactMap(\.event.notes).first
            var names: [String] = []
            for name in group.compactMap(\.event.calendar) where !names.contains(name) { names.append(name) }
            event.calendar = names.isEmpty ? nil : names.formatted(.list(type: .and).locale(Locale(identifier: "en_GB")))
            return event
        }
        .sorted { ($0.start, $0.title, $0.id) < ($1.start, $1.title, $1.id) }
    }
}
