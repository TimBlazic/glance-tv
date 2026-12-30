#if DEBUG
import Core
import SwiftUI

/// Made-up content for previews and the simulator. Release builds leave this folder out.
enum Demo {
    static let lookup = PictureLookup { Bundle.main.url(forResource: $0.id, withExtension: "jpg") }

    static func snapshot(now: Date = .now) -> Snapshot {
        func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            Calendar.current.date(byAdding: DateComponents(day: day, hour: hour, minute: minute), to: Calendar.current.startOfDay(for: now))!
        }
        func euros(_ amount: Int) -> Money { Money(minorUnits: amount * 100, currency: "EUR") }
        func ago(_ minutes: Double) -> Date { now - minutes * 60 }
        let new = [3, 1, 4, 2, 0, 5, 3, 2, 6, 4, 1, 3, 2, 7, 4, 2, 3, 1, 5, 2, 4, 3, 4, 2, 6, 5, 11, 7]
        var followers = 2_431 - new.reduce(0, +)
        let days = [XStats.Day(date: at(-28, 9), followers: followers)] + new.enumerated().map { index, count in
            followers += count
            return XStats.Day(date: at(index - 27, 9), followers: followers)
        }
        func post(_ text: String, _ day: Int, _ views: Int, _ likes: Int, _ replies: Int) -> XStats.Post {
            .init(id: text, text: text, date: at(day, 9), views: views, likes: likes, reposts: 0, replies: replies)
        }
        let month = [150, 0, 90, 240, 60, 0, 310, 120, 180, 0, 75, 205, 0, 60, 420, 150, 30, 0, 240, 180, 95, 0, 330, 60, 0, 45, 640, 530, 0, 0, 0]
        let today = Calendar.current.component(.day, from: now)
        func start(_ unit: Calendar.Component) -> Date { Calendar.current.dateInterval(of: unit, for: now)!.start }
        func cents(_ values: [Int]) -> [Int] { values.map { $0 * 100 } }
        return Snapshot(
            made: now,
            firstName: "Demo",
            agents: .connected(updated: now, Agents(
                questions: [
                    .init(
                        id: "1", text: "Should I move the last two customers to the new checkout?",
                        context: "Everyone else is already on it and no payment has failed since Friday. After the move I can delete the old checkout.",
                        project: "shop", tool: "Claude", asked: ago(12),
                        steps: [.init(time: ago(22), text: "Moved 41 customers"), .init(time: ago(17), text: "Checked every payment since Friday"), .init(time: ago(12), text: "Stopped to ask you")]
                    ),
                    .init(id: "2", text: "The landing page is ready. Publish it?", project: "website", tool: "Claude", asked: ago(40)),
                ],
                running: [
                    .init(id: "3", project: "mobile app", text: "Running the tests", time: ago(6)),
                    .init(id: "4", project: "docs", text: "Rewriting the pricing page", time: ago(18)),
                    .init(id: "5", project: "tv", text: "Drawing icons", time: ago(31)),
                ],
                finished: [
                    .init(id: "6", project: "invoices", text: "The invoices are ready", time: ago(68)),
                    .init(id: "7", project: "shop", text: "Fixed the discount code", time: ago(100)),
                ]
            )),
            usage: .connected(updated: now, Usage(
                meters: [
                    UsageMeter(tool: "Claude", window: .fiveHours, percent: 61, resets: now + 8_400),
                    UsageMeter(tool: "Claude", window: .week, percent: 48, resets: at(3, 9)),
                    UsageMeter(tool: "Grok Bot", window: .week, percent: 23, resets: at(5, 14), read: ago(9)),
                ],
                projects: [("shop", 38), ("mobile app", 24), ("website", 19), ("docs", 12), ("invoices", 7)].map { .init(project: $0.0, tool: "Claude", percent: $0.1) }
            )),
            earnings: .connected(updated: now, Earnings(
                periods: [
                    .init(kind: .week, start: at(-6, 0), total: [euros(1_605)], before: [euros(1_115)], bars: cents([0, 330, 60, 0, 45, 640, 530])),
                    .init(kind: .month, start: start(.month), total: [euros(month.prefix(today).reduce(0, +))], before: [euros(3_740)], bars: cents(month)),
                    .init(kind: .quarter, start: at(-90, 0), total: [euros(11_075)], before: [euros(7_975)], bars: cents([620, 710, 840, 690, 780, 740, 810, 760, 910, 850, 640, 1_115, 1_610])),
                    .init(kind: .year, start: start(.year), total: [euros(29_170)], before: [euros(17_790)], bars: cents([1_240, 1_480, 1_390, 1_760, 2_050, 2_210, 2_600, 2_480, 2_890, 3_120, 3_740, 4_210])),
                ],
                recurring: [euros(1_860)], subscribers: 62,
                latest: [(20.0, 500), (100, 30), (1_300, 600), (1_800, 40), (3_100, 45)].map { .init(id: "\($0.0)", date: ago($0.0), amount: euros($0.1)) }
            )),
            x: .connected(updated: now, XStats(name: "Demo", handle: "demo", followers: followers, days: days, posts: [
                post("My TV now tells me which agent is stuck", -1, 9_120, 214, 31),
                post("New checkout is live for almost everyone", -2, 5_480, 96, 18),
                post("Moved every invoice in one evening", -4, 3_640, 71, 8),
                post("One screen for my whole week", -10, 41_300, 1_204, 96),
                post("Why I stopped using five apps", -14, 22_700, 640, 52),
                post("Four agents, one evening", -18, 18_900, 512, 44),
            ], month: .init(start: start(.month), views: 104_380, posts: 9, updated: now))),
            calendar: .connected(updated: now, [
                CalendarEvent(id: "1", title: "Client call", start: at(0, 23, 30), end: at(0, 23, 55), origin: .google),
                CalendarEvent(id: "2", title: "Dentist", start: at(1, 9, 30), origin: .apple),
                CalendarEvent(id: "3", title: "Design review", start: at(1, 13), end: at(1, 14, 30), origin: .google, place: "Office, second floor", calendar: "Work", notes: "Bring the new home screen.\nDecide what goes first."),
                CalendarEvent(id: "4", title: "Football", start: at(2, 18), origin: .apple),
                CalendarEvent(id: "5", title: "Dinner with friends", start: at(3, 20), origin: .apple),
                CalendarEvent(id: "6", title: "Lunch at home", start: at(5, 11), origin: .apple),
                CalendarEvent(id: "7", title: "Night train", start: at(8, 22), end: at(9, 7, 20), origin: .apple, place: "Main station", calendar: "Travel"),
                CalendarEvent(id: "8", title: "Winter holiday", start: at(9, 0), end: at(13, 0) - 1, isAllDay: true, origin: .apple, calendar: "Family"),
                CalendarEvent(id: "9", title: "Coffee with Ana", start: at(-3, 10), end: at(-3, 11), origin: .apple, calendar: "Home"),
            ]),
            vision: .connected(updated: now, Vision(year: 2027, goals: [
                .init(picture: Photo(id: "demo-fortuna"), title: "Two weeks off", note: "Paid for by the shop", live: LiveGoal(metric: .mrr, target: 3_000)),
                .init(picture: Photo(id: "demo-general"), title: "Summit", note: "On the top by August", done: 3, total: 8),
                .init(picture: Photo(id: "demo-rider"), title: "Learn to ride", note: "A lesson every week"),
                .init(picture: Photo(id: "demo-herakles"), title: "Get stronger", note: "Three times a week"),
                .init(picture: Photo(id: "demo-ugolino"), title: "Worry less", note: "Phone off at nine"),
            ])),
            sent: [
                SentLink(target: .video("demo"), title: "How to cast a horse in bronze", detail: "Workshop Stories", picture: Photo(id: "rider"), sender: "Mac", sent: ago(1)),
                SentLink(target: .video("demo2"), title: "A day in old Rome", detail: "Slow Travel", picture: Photo(id: "demo-fortuna"), sender: "Mac", sent: ago(300)),
                SentLink(target: .video("demo3"), title: "Twelve labours in ten minutes", detail: "Short Myths", picture: Photo(id: "demo-herakles"), sender: "Mac", sent: ago(900)),
            ]
        )
    }

    static let song = SentLink(target: .song("1"), title: "Night Drive", detail: "Northern Rooms", picture: Photo(id: "demo-herakles"), sender: "Mac", sent: .now)

    /// -alert question or -alert payment shows that banner after a moment.
    static func alert(_ name: String?) -> News? {
        switch name {
        case "question": .question(.init(id: "9", text: "All tests pass. Should I send the new version to the testers?", project: "mobile app", tool: "Claude", asked: .now))
        case "payment": .payment(.init(id: "9", date: .now, amount: Money(minorUnits: 24_000, currency: "EUR")))
        default: nil
        }
    }

    static func broken(now: Date = .now) -> Snapshot {
        var snapshot = snapshot(now: now)
        let old = now - 5 * 3_600
        snapshot.agents = .connected(updated: old, snapshot.agents.value!)
        snapshot.usage = .connected(updated: old, snapshot.usage.value!)
        snapshot.earnings = .failing("Stripe does not accept this key", updated: old, snapshot.earnings.value)
        snapshot.x = .failing("X does not accept these keys", updated: nil, nil)
        snapshot.calendar = .failing("Calendar access was turned off", updated: nil, nil)
        snapshot.sent = []
        snapshot.pulls = pulls(now: old).failed("Run gh auth login in Terminal")
        return snapshot
    }

    /// -home agents,mrr,week shows only these, in this order. -home none shows no part. -later does the same after a few seconds.
    static func home(_ key: String = "home") -> HomeLayout? {
        UserDefaults.standard.string(forKey: key).map { names in
            let on = names.split(separator: ",").compactMap { HomePart(rawValue: String($0)) }
            return HomeLayout(items: on.map { .init($0) } + HomePart.allCases.filter { !on.contains($0) }.map { .init($0, isOn: false) })
        }
    }

    static func named(_ name: String?) -> Snapshot? {
        var snapshot = state(name)
        snapshot?.home = home()
        // -own YES is for a photo sent from the Mac.
        if UserDefaults.standard.bool(forKey: "own") { snapshot?.ownBackground = Photo(id: "demo-fortuna") }
        snapshot?.calendars = name == "long" ? (0..<16).map {
            SharedCalendar(id: "\($0)", name: "\($0 + 1) Everything the whole office needs to know", account: ["iCloud", "Gmail", "A company with a long name", "Other"][$0 / 4], color: 0x465CD6 + $0 * 9_000)
        } : [
            SharedCalendar(id: "family", name: "Family", account: "iCloud", color: 0xFF9500), SharedCalendar(id: "home", name: "Home", account: "iCloud", color: 0x34C759),
            SharedCalendar(id: "work", name: "Work", account: "Gmail", color: 0x4285F4),
        ]
        // -calendars off switches them all off.
        if UserDefaults.standard.string(forKey: "calendars") == "off" {
            for index in snapshot?.calendars?.indices ?? 0..<0 { snapshot?.calendars?[index].isOn = false }
            snapshot?.calendar = .connected(updated: .now, [])
        }
        snapshot?.updateGoals()
        return snapshot?.forHome
    }

    private static func state(_ name: String?) -> Snapshot? {
        switch name {
        case "broken": broken()
        case "empty": empty()
        case "long": long()
        case "none": nil
        default: usual()
        }
    }

    private static func usual(now: Date = .now) -> Snapshot {
        var snapshot = snapshot(now: now)
        snapshot.pulls = pulls(now: now)
        snapshot.weather = Weather(celsius: 8, read: now)
        return snapshot
    }

    private static func pulls(now: Date) -> Source<[PullRequest]> {
        .connected(updated: now, [
            .init(id: "1", title: "Send receipts in the customer's language", project: "shop", number: 214, author: "maja", reason: .review, updated: now - 1_500),
            .init(id: "2", title: "Remember the last open tab", project: "mobile-app", number: 88, reason: .ready, updated: now - 9_000),
            .init(id: "3", title: "Load the price list twice as fast", project: "website", number: 41, reason: .checks, updated: now - 90_000),
        ])
    }

    static func long(now: Date = .now) -> Snapshot {
        var snapshot = snapshot(now: now)
        snapshot.weather = Weather(celsius: -12.4, read: now)
        snapshot.pulls = .connected(updated: now, (0..<14).map {
            .init(id: "\($0)", title: "Move everything about invoices, receipts and reminders into one place and remove the old code for it", project: "a-project-with-a-very-long-name-indeed", number: 12_345 + $0, author: "someone-with-a-long-name", reason: .review, updated: now - 90_000)
        })
        snapshot.firstName = "Maximiliana"
        let text = "Every customer is moved and the old checkout has had no orders since Friday evening, so may I delete it together with its tables?"
        snapshot.agents = .connected(updated: now, Agents(questions: (1...3).map {
            .init(id: "\($0)", text: "\(["First", "Second", "Third"][$0 - 1]): \(text)", project: "a-project-with-a-very-long-name-indeed", tool: "Claude", asked: now - 90_000)
        }))
        if var earnings = snapshot.earnings.value {
            let amounts = ["EUR", "USD", "GBP"].map { Money(minorUnits: 123_456_700, currency: $0) }
            earnings.recurring = amounts
            for index in earnings.periods.indices { earnings.periods[index].total = amounts }
            snapshot.earnings = .connected(updated: now, earnings)
        }
        if var stats = snapshot.x.value {
            stats.followers = 1_234_567
            stats.month?.views = 123_456_789
            stats.month?.updated = now - 4 * 86_400
            stats.posts = (0..<5).map { .init(id: "\($0)", text: $0 == 2 ? "Short one" : text, date: now - Double($0) * 90_000, views: 12_345, likes: 1_234, reposts: 3, replies: 123) }
            snapshot.x = .failing("This month's $2 for X is used up", updated: now, stats)
        }
        snapshot.calendar = .connected(updated: now, (-14...60).flatMap { fullDay($0, now: now, notes: text) })
        return snapshot
    }

    private static func fullDay(_ day: Int, now: Date, notes: String) -> [CalendarEvent] {
        let start = Calendar.current.date(byAdding: .day, value: day, to: Calendar.current.startOfDay(for: now))!
        return (0..<12).map { index in
            let from = start + Double(index + 8) * 3_600
            return CalendarEvent(
                id: "\(day) \(index)", title: "Quarterly planning with everyone from the office", start: from, end: from + 3_600, isAllDay: index == 3, origin: .google,
                place: "A meeting room with a very long name on the fourth floor of the old building, entrance from the courtyard",
                calendar: "Everything the whole office needs to know", notes: "\(notes)\n\(notes)"
            )
        }
    }

    static func empty(now: Date = .now) -> Snapshot {
        Snapshot(
            made: now, firstName: "Demo", agents: .connected(updated: now, Agents(questions: [])), usage: .failing("Claude Code is not signed in on your Mac", updated: now, Usage(meters: [])),
            earnings: .connected(updated: now, Earnings(periods: [.init(kind: .month, start: now, total: [], before: [], bars: [0])], recurring: [], subscribers: 0, latest: [])),
            x: .connected(updated: now, XStats(name: "Demo", handle: "demo", followers: 12, month: .init(start: Calendar.current.dateInterval(of: .month, for: now)!.start, views: 0, posts: 0, updated: now))), calendar: .connected(updated: now, []),
            vision: .connected(updated: now, Vision(year: 2027, goals: []))
        )
    }
}

/// Opens with -demo. Takes -screen and -data to go straight to one screen in one state. With -busy new data arrives every second.
struct DemoHome: View {
    @State private var seconds = 0
    @State private var isRefreshing = false
    @State private var result: String?
    @State private var alert: News?
    @State private var snapshot = Demo.named(UserDefaults.standard.string(forKey: "data"))

    var body: some View {
        screen.task {
            guard let later = Demo.home("later") else { return }
            try? await Task.sleep(for: .seconds(6))
            snapshot?.home = later
            snapshot = snapshot?.forHome
        }
        .newsBanner(alert) { _ in alert = nil }
        .onChange(of: alert) { if alert != nil { Chime.shared.play() } }
        .task {
            try? await Task.sleep(for: .seconds(2))
            alert = Demo.alert(UserDefaults.standard.string(forKey: "alert"))
        }
        .task {
            guard ProcessInfo.processInfo.arguments.contains("-busy") else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                seconds += 1
            }
        }
    }

    @ViewBuilder private var screen: some View {
        let defaults = UserDefaults.standard
        var snapshot = snapshot
        let _ = {
            guard seconds > 0, var x = snapshot?.x.value else { return }
            x.followers += seconds
            snapshot?.x = .connected(updated: .now, x)
        }()
        // -pictures <count> and -texts none or some thin out the vision board.
        let _ = {
            guard var vision = snapshot?.vision.value, let count = defaults.string(forKey: "pictures").flatMap({ Int($0) }) else { return }
            vision.goals = Array(vision.goals.prefix(count))
            for index in vision.goals.indices {
                switch defaults.string(forKey: "texts") {
                case "none": vision.goals[index] = .init(picture: vision.goals[index].picture)
                case "some" where index % 2 == 0: vision.goals[index].title = ""
                case "some": vision.goals[index].note = ""
                default: break
                }
            }
            snapshot?.vision = .connected(updated: .now, vision)
        }()
        Group {
            switch defaults.string(forKey: "screen") {
            case "code": CodeView(code: "482915", expires: .now + 300)
            case "connected": ConnectedView {}
            case "music": HomeView(snapshot: snapshot, opening: Demo.song)
            case "period": EarnedView(source: snapshot?.earnings ?? .notConnected, now: .now, isChoosing: true)
            // -first <number> starts the row that many days after today, or before it with an m in front. -day opens the details of a day the same way.
            case "days":
                WeekView(
                    source: snapshot?.calendar ?? .notConnected, calendars: snapshot?.calendars ?? [], now: .now, first: Self.number("first") ?? 0,
                    opened: Self.number("day").flatMap { Calendar.current.date(byAdding: .day, value: $0, to: Calendar.current.startOfDay(for: .now)) },
                    showsCalendars: defaults.bool(forKey: "choosing")
                )
            case let name: HomeView(snapshot: snapshot, path: Self.path(name))
            }
        }
        .environment(\.status, "Demo data")
        .environment(\.refresh, Refreshing(isRunning: isRefreshing, result: result) { _ in
            isRefreshing = true
            Task {
                try? await Task.sleep(for: .seconds(2))
                isRefreshing = false
                result = "Updated"
            }
        })
        // -away YES is for a Mac that is not there.
        .environment(\.calendarSwitch, CalendarSwitch(isAway: defaults.bool(forKey: "away")) { id, isOn in
            guard let index = self.snapshot?.calendars?.firstIndex(where: { $0.id == id }) else { return }
            self.snapshot?.calendars?[index].isOn = isOn
        })
        .environment(\.pictureURL, Demo.lookup)
    }

    private static func number(_ key: String) -> Int? {
        UserDefaults.standard.string(forKey: key).flatMap { Int($0.replacing("m", with: "-")) }
    }

    private static func path(_ name: String?) -> [Screen] {
        let screens: [String: [Screen]] = [
            "agents": [.agents], "agent": [.agents, .agent("1")], "week": [.week], "earned": [.earned], "vision": [.vision],
            "x": [.x], "usage": [.usage], "pulls": [.pulls], "background": [.background], "sent": [.sent],
        ]
        return name.flatMap { screens[$0] } ?? []
    }
}

#Preview("Demo data") { DemoHome() }
#Preview("Nothing connected") { HomeView(snapshot: nil) }
#endif
