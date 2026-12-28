#if DEBUG
import Core
import SwiftUI

/// Made-up content for previews and the simulator. Release builds leave this folder out.
enum Demo {
    static let pictures = (1...4).map { Photo(id: "vision-\($0)") }
    static let lookup = PictureLookup { Bundle.main.url(forResource: $0.id, withExtension: "jpg") }

    static func snapshot(now: Date = .now) -> Snapshot {
        func at(_ day: Int, _ hour: Int) -> Date {
            let start = Calendar.current.startOfDay(for: now)
            return Calendar.current.date(byAdding: DateComponents(day: day, hour: hour), to: start)!
        }
        return Snapshot(
            made: now,
            firstName: "Demo",
            agents: .connected(updated: now, Agents(questions: [
                .init(id: "1", text: "Can I run the database migration on staging?", project: "shop", tool: "Claude", asked: now - 12 * 60),
                .init(id: "2", text: "Which of the two headers should I keep?", project: "website", tool: "Grok Bot", asked: now - 41 * 60),
            ], working: 3)),
            usage: .connected(updated: now, [
                UsageMeter(id: "1", name: "Claude 5h", percent: 48), UsageMeter(id: "2", name: "Claude", percent: 71), UsageMeter(id: "3", name: "Grok Bot", percent: 22),
            ]),
            earnings: .connected(updated: now, Earnings(month: [Money(minorUnits: 4_210_00, currency: "EUR")], recurring: [Money(minorUnits: 1_860_00, currency: "EUR")])),
            x: .connected(updated: now, XStats(followers: 1_284, days: [.init(date: at(-7, 0), followers: 1_246)])),
            calendar: .connected(updated: now, [
                CalendarEvent(id: "1", title: "Client call", start: at(1, 14), origin: .google),
                CalendarEvent(id: "2", title: "Gym", start: at(1, 18), origin: .apple),
                CalendarEvent(id: "3", title: "Dentist", start: at(2, 9), origin: .apple),
                CalendarEvent(id: "4", title: "Invoices", start: at(4, 0), isAllDay: true, origin: .google),
            ]),
            vision: .connected(updated: now, pictures)
        )
    }
}

struct DemoHome: View {
    var body: some View {
        HomeView(snapshot: Demo.snapshot(), status: "Demo data").environment(\.pictureURL, Demo.lookup)
    }
}

#Preview("Demo data") { DemoHome() }
#Preview("Nothing connected") { HomeView(snapshot: nil, status: "Waiting for your Mac") }
#Preview("Code") { CodeView(code: "482915", expires: .now + 300) }
#endif
