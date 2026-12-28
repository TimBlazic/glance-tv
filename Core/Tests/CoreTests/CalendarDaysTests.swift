import Foundation
import Testing
@testable import Core

@Suite struct CalendarDaysTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Ljubljana")!
        return calendar
    }()

    private func at(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour, minute: minute))!
    }

    private func event(_ id: String, _ start: Date, _ end: Date, isAllDay: Bool = false) -> CalendarEvent {
        CalendarEvent(id: id, title: id, start: start, end: end, isAllDay: isAllDay, origin: .apple)
    }

    @Test func anEventOverMidnightIsOnBothDays() {
        let train = event("train", at(1, 5, 22), at(1, 6, 7))
        #expect([train].on(at(1, 5), calendar: calendar) == [train] && [train].on(at(1, 6), calendar: calendar) == [train])
        #expect(train.span(on: at(1, 5), calendar: calendar) == .hours(from: at(1, 5, 22), to: nil))
        #expect(train.span(on: at(1, 6), calendar: calendar) == .hours(from: nil, to: at(1, 6, 7)))
        let party = event("party", at(1, 5, 20), at(1, 6))
        #expect([party].on(at(1, 6), calendar: calendar).isEmpty)
        #expect(party.span(on: at(1, 5), calendar: calendar) == .hours(from: at(1, 5, 20), to: at(1, 6)))
    }

    @Test func anEventOverSeveralDaysFillsTheDaysBetween() {
        let trip = event("trip", at(1, 5, 12), at(1, 8, 12)), call = event("call", at(1, 6, 9), at(1, 6, 10))
        #expect(trip.span(on: at(1, 6), calendar: calendar) == .allDay)
        #expect([call, trip].on(at(1, 6), calendar: calendar).map(\.id) == ["trip", "call"])
        #expect([call, trip].on(at(1, 9), calendar: calendar).isEmpty)
    }

    @Test func allDayEventsEndWithTheirLastDay() {
        let holiday = event("holiday", at(1, 5), at(1, 7) - 1, isAllDay: true)
        #expect([4, 5, 6, 7].map { [holiday].on(at(1, $0), calendar: calendar).count } == [0, 1, 1, 0])
    }

    /// On 28 March 2027 the day has 23 hours, on 31 October 25.
    @Test func daysWhenTheClockChangesAreWhole() {
        for (month, day) in [(3, 28), (10, 31)] {
            let late = event("late", at(month, day, 23), at(month, day, 23, 30)), early = event("early", at(month, day, 1), at(month, day, 1, 30))
            #expect([late, early].on(at(month, day), calendar: calendar).map(\.id) == ["early", "late"])
            #expect([late, early].on(at(month, day) - 3_600, calendar: calendar).isEmpty)
        }
    }

    @Test func theWeekLeavesOutWhatIsOverAndWhatIsLater() {
        let events = [event("yesterday", at(1, 4, 9), at(1, 4, 10)), event("now", at(1, 5, 9), at(1, 5, 11)), event("later", at(1, 12, 9), at(1, 12, 10))]
        #expect(events.thisWeek(now: at(1, 5, 10), calendar: calendar).map(\.id) == ["now"])
    }

    @Test func aFullCalendarIsStillKeptOnTheTV() throws {
        let defaults = try #require(UserDefaults(suiteName: "calendar days"))
        defer { defaults.removePersistentDomain(forName: "calendar days") }
        let now = Date.now, notes = String(repeating: "a", count: 300)
        var events: [CalendarEvent] = []
        for index in 0..<1_000 {
            let start = now + Double(index) * 5_000
            events.append(CalendarEvent(id: "\(index)", title: "Meeting", start: start, end: start + 3_600, origin: .google, notes: notes))
        }
        var snapshot = Snapshot(made: now)
        snapshot.calendar = .connected(updated: now, events)
        let cache = SnapshotCache(defaults: defaults)
        #expect(cache.save(snapshot))
        let kept = try #require(cache.load()?.calendar.value)
        #expect(kept.count > 100 && kept.count < 130 && kept.allSatisfy { $0.notes == nil })
    }
}
