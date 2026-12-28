import Core
import CoreGraphics
@testable import Feeds
import Foundation
import Testing

@Suite struct CalendarsTests {
    private let day = Date(timeIntervalSince1970: 1_798_416_000)

    private func found(_ title: String, _ calendar: String, hour: Double = 9, hours: Double = 1, allDay: Bool = false, shared: String? = nil, notes: String? = nil) -> FoundEvent {
        let start = day + hour * 3_600
        return FoundEvent(event: CalendarEvent(id: "\(title) \(calendar) \(hour)", title: title, start: start, end: start + hours * 3_600, isAllDay: allDay, origin: .apple, calendar: calendar, notes: notes), shared: shared, calendar: calendar)
    }

    @Test func showsAnEventFromTwoCalendarsOnce() throws {
        let merged = FoundEvent.merged([found("Team  lunch", "Work", notes: "Bring cake"), found("team lunch ", "Home")])
        let event = try #require(merged.first)
        #expect(merged.count == 1 && event.calendar == "Home and Work" && event.notes == "Bring cake")
        #expect(FoundEvent.merged([found("Lunch", "A"), found("Lunch", "B"), found("Lunch", "C")]).map(\.calendar) == ["A, B and C"])
        // The same event can have another title in the other account.
        #expect(FoundEvent.merged([found("Lunch", "Work", shared: "1"), found("Lunch (copy)", "Home", shared: "1")]).count == 1)
    }

    @Test func keepsEventsThatDiffer() {
        #expect(FoundEvent.merged([found("Lunch", "Work"), found("Lunch", "Home", hour: 10)]).count == 2)
        #expect(FoundEvent.merged([found("Lunch", "Work", shared: "1"), found("Lunch", "Home", hours: 2, shared: "1")]).count == 2)
        #expect(FoundEvent.merged([found("Trip", "Work", hour: 0, hours: 24, allDay: true), found("Trip", "Home", hour: 0, hours: 24)]).count == 2)
        #expect(FoundEvent.merged([found("Lunch", "Work", shared: "1"), found("Dinner", "Home", shared: "2")]).count == 2)
        #expect(FoundEvent.merged([found("Lunch", "Work", shared: ""), found("Dinner", "Home", shared: "")]).count == 2)
        // Two alike in one calendar, and once more in the other.
        #expect(FoundEvent.merged([found("Call", "Work"), found("Call", "Work"), found("Call", "Home")]).count == 2)
    }

    @Test func mergesRepeatsAndWholeDays() {
        let repeats = (0..<5).flatMap { week in ["Work", "Home"].map { found("Standup", $0, hour: Double(week * 168 + 9), shared: "s") } }
        let merged = FoundEvent.merged(repeats)
        #expect(merged.count == 5 && Set(merged.map(\.id)).count == 5 && merged == merged.sorted { $0.start < $1.start })
        #expect(merged == FoundEvent.merged(repeats.reversed()))
        #expect(FoundEvent.merged(["Work", "Home"].map { found("Holiday", $0, hour: 0, hours: 72, allDay: true) }).count == 1)
    }

    @Test func hidesAddressesOnTheTV() {
        func calendar(_ name: String, _ account: String) -> SharedCalendar { SharedCalendar(id: name + account, name: name, account: account, color: 0) }
        let shown = [
            calendar("one@gmail.com", "one@gmail.com"), calendar("Work", "Two@Gmail.com"), calendar("Home", "iCloud"),
            calendar("Team (me@example.com)", "me@example.com"), calendar("one@gmail.com", "Google"),
        ].forTV
        #expect(shown.map(\.account) == ["Gmail", "Gmail 2", "iCloud", "example.com", "Google"])
        #expect(shown.map(\.name) == ["Gmail", "Work", "Home", "Team (example.com)", "Gmail"])
        #expect(!shown.contains { $0.name.contains("@") || $0.account.contains("@") })
        #expect(shown.byAccount.count == 5 && !shown.isAllOff && ![SharedCalendar]().isAllOff)
    }

    @Test func readsColors() {
        #expect(CalendarFeed.color(CGColor(srgbRed: 1, green: 0.5, blue: 0, alpha: 1)) == 0xFF8000)
        #expect(CalendarFeed.color(nil) == 0x8E8E93)
    }
}
