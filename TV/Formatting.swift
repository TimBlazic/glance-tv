import Core
import SwiftUI

extension Locale {
    static let app = Locale(identifier: "en_GB")
}

extension Date {
    var clock: String { formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(.app)) }
    var dayName: String { formatted(.dateTime.weekday(.wide).locale(.app)) }
    var fullDay: String { "\(dayName) \(formatted(.dateTime.day().month(.wide).locale(.app)))" }

    func dayLabel(now: Date) -> String {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: now), to: Calendar.current.startOfDay(for: self)).day
        return switch days {
        case 0: "Today"
        default: formatted(.dateTime.weekday(.abbreviated).locale(.app))
        }
    }

    func ago(now: Date) -> String {
        now.timeIntervalSince(self) < 60 ? "just now" : "\(length(now: now)) ago"
    }

    func length(now: Date) -> String {
        let minutes = max(1, Int(now.timeIntervalSince(self) / 60))
        return switch minutes {
        case ..<60: "\(minutes) min"
        case ..<1440: "\(minutes / 60) h"
        default: "\(minutes / 1440) d"
        }
    }

    func countdown(now: Date) -> String {
        let minutes = max(1, Int((timeIntervalSince(now) / 60).rounded(.up)))
        func part(_ count: Int, _ unit: String) -> String? { count == 0 ? nil : "\(count) \(unit)\(count == 1 ? "" : "s")" }
        return "In " + [part(minutes / 60, "hour"), part(minutes % 60, "minute")].compactMap(\.self).joined(separator: " and ")
    }

    func recentDay(now: Date) -> String {
        if Calendar.current.isDate(self, inSameDayAs: now) { return "Today" }
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now)!
        if Calendar.current.isDate(self, inSameDayAs: yesterday) { return "Yesterday" }
        return now.timeIntervalSince(self) < 6 * 86_400 ? dayName : dayAndMonth
    }

    var dayAndMonth: String { formatted(.dateTime.day().month(.wide).locale(.app)) }
}

extension Int {
    var spelledOut: String {
        let formatter = NumberFormatter()
        formatter.locale = .app
        formatter.numberStyle = .spellOut
        return self > 10 ? "\(self)" : formatter.string(from: self as NSNumber)?.capitalized ?? "\(self)"
    }
}

extension [CalendarEvent] {
    func thisWeek(now: Date) -> [CalendarEvent] {
        let today = Calendar.current.startOfDay(for: now)
        let end = Calendar.current.date(byAdding: .day, value: 7, to: today)!
        return filter { $0.start < end && ($0.isAllDay ? $0.end > today : $0.end > now) }.sorted { $0.start < $1.start }
    }

    /// Events that touch the day, also the ones that began before it.
    func on(_ day: Date) -> [CalendarEvent] {
        let start = Calendar.current.startOfDay(for: day), end = Calendar.current.date(byAdding: .day, value: 1, to: start)!
        return filter { $0.start < end && ($0.end > start || $0.start == start) }
            .sorted { ($0.isAllDay ? 0 : 1, $0.start) < ($1.isAllDay ? 0 : 1, $1.start) }
    }
}

extension Usage {
    /// Without limits that have started over since they were read.
    func meters(now: Date) -> [UsageMeter] { meters.filter { $0.resets.map { $0 > now } ?? true } }
}

extension [Money] {
    var main: String { first?.formatted() ?? "0" }
    var others: String? { count > 1 ? "and " + dropFirst().map { $0.formatted() }.joined(separator: ", ") : nil }
}

struct PictureLookup: Sendable {
    var received = 0
    var url: @Sendable (Photo) -> URL?
}

extension EnvironmentValues {
    @Entry var pictureURL = PictureLookup { _ in nil }
}
