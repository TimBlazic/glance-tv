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
        case 1: "Tomorrow"
        default: formatted(.dateTime.weekday(.abbreviated).locale(.app))
        }
    }

    func ago(now: Date) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(self) / 60))
        return switch minutes {
        case 0: "just now"
        case ..<60: "\(minutes) min ago"
        case ..<1440: "\(minutes / 60) h ago"
        default: "\(minutes / 1440) d ago"
        }
    }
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
        return filter { $0.start < end && ($0.isAllDay ? $0.start >= today : $0.start >= now) }.sorted { $0.start < $1.start }
    }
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
