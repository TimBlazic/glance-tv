import XCTest

/// Walks every screen with the remote, the way a person on the sofa does, and looks for buttons it cannot get to.
@MainActor final class RemoteTests: XCTestCase {
    private let app = XCUIApplication()
    private let directions: [XCUIRemote.Button] = [.down, .right, .up, .left]

    override func setUp() async throws { continueAfterFailure = true }

    func testHome() { check(nil, from: ["normal"]) }
    func testHomeWithLongTexts() { check(nil, from: ["long"]) }
    func testHomeWithLittle() { check(nil, from: ["empty", "none"]) }
    func testHomeWithProblems() { check(nil, from: ["broken"]) }

    /// The places themselves are checked for every choice in HomeLayoutTests.
    func testHomeWithChosenParts() {
        let choices: [(String, Int)] = [
            ("none", 0), ("vision", 1), ("usage", 1), ("earned", 1), ("agents,vision", 2), ("week,vision", 2), ("views,mrr,vision", 3), ("agents,followers", 2),
            ("earned,mrr,followers,views", 4), ("agents,earned,mrr,followers,views", 5), ("week,usage,agents,views,earned,vision", 6), ("week,agents,usage", 3),
            ("week,agents,usage,earned,mrr,followers,views,vision", 8), ("usage,week,earned,mrr,followers,views,vision", 7), ("mrr,week", 2),
        ]
        for (home, count) in choices { check(nil, from: ["normal"], ["-home", home], count: count + 4) }
    }

    /// Turned off on the Mac while it has focus, or while its screen is open.
    func testPartsTurnedOffWhileInUse() {
        for (later, expected) in [("week,usage", "This week"), ("earned,agents", "Agents need you"), ("none", "Change background")] {
            app.launchArguments = ["-demo", "-busy", "-later", later]
            app.launch()
            XCTAssert(app.buttons.firstMatch.waitForExistence(timeout: 20))
            sleep(1)
            if expected == "Agents need you" { press(.right); XCTAssert(press(.up).hasPrefix("Earned"), label); XCTAssert(press(.right).hasPrefix("MRR"), label) }
            sleep(7)
            XCTAssert(label.hasPrefix(expected), "\(later): \(label) has focus")
        }
        launch("week", "normal", ["-later", "mrr,vision"])
        XCTAssert(app.buttons["Change background"].waitForExistence(timeout: 12), "the screen stays open")
        sleep(1)
        XCTAssert(label.hasPrefix("MRR"), label)
        launch("week", "normal", ["-later", "week"])
        sleep(8)
        XCTAssert(app.buttons["Back to home"].exists, "the screen closes")
    }

    func testABannerComesAndGoesWithoutTakingFocus() {
        app.launchArguments = ["-demo", "-alert", "question"]
        app.launch()
        let banner = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'mobile app needs you'")).firstMatch
        XCTAssert(banner.waitForExistence(timeout: 20))
        XCTAssert(label.hasPrefix("Agents need you"), label)
        XCTAssert(press(.right).hasPrefix("This week"), label)
        XCTAssert(banner.waitForNonExistence(timeout: 15))
        XCTAssert(label.hasPrefix("This week"), label)
    }

    func testViewsOpenX() {
        app.launchArguments = ["-demo", "-busy", "-home", "views"]
        app.launch()
        XCTAssert(app.buttons.firstMatch.waitForExistence(timeout: 20))
        sleep(1)
        XCTAssert(label.hasPrefix("Views on posts, last 30 days"), label)
        press(.select)
        XCTAssert(app.buttons["Best in 30 days"].waitForExistence(timeout: 5))
        XCTAssert(press(.menu).hasPrefix("Views on posts, last 30 days"), label)
    }

    /// Goes round the home screen, opens everything and expects to come back to the same place.
    func testHomeOpensAndReturns() {
        app.launchArguments = ["-demo", "-busy"]
        app.launch()
        XCTAssert(app.buttons.firstMatch.waitForExistence(timeout: 20))
        var opened: Set<String> = []
        for step in [nil, .right, .right, .up, .left, .left, .left, .up] as [XCUIRemote.Button?] {
            if let step { XCUIRemote.shared.press(step) }
            usleep(500_000)
            let item = focused
            XCUIRemote.shared.press(.select)
            XCTAssert(app.buttons["Back to home"].waitForExistence(timeout: 5), "\(item ?? "nothing") does not open")
            XCUIRemote.shared.press(.menu)
            XCTAssert(app.buttons["Change background"].waitForExistence(timeout: 5), "\(item ?? "nothing") does not close")
            usleep(500_000)
            XCTAssertEqual(focused, item)
            print("OPENED \(item ?? "")")
            opened.insert(item ?? "")
        }
        XCTAssertEqual(opened.count, 8, "\(opened.sorted())")
        XCUIRemote.shared.press(.menu)
        XCTAssert(app.wait(for: .runningBackground, timeout: 5) || app.state != .runningForeground, "Menu does not leave the app")
    }
    func testAgents() { check("agents") }
    func testAgent() { check("agent") }
    func testWeek() { check("week", from: ["broken"]) }

    /// Goes over the end of the week and back over its start, one day at a time.
    func testWeekMovesDayByDay() {
        launch("week", "normal")
        let today = label
        XCTAssert(today.hasPrefix("Today, "), today)
        var seen = [today]
        for _ in 0..<9 { seen.append(press(.right)) }
        XCTAssertEqual(Set(seen).count, 10, "\(seen)")
        XCTAssert(app.buttons["Today"].exists && !app.buttons[today].exists)
        XCTAssertEqual(press(.up), "Calendars")
        XCTAssertEqual(press(.up), "Back to home")
        XCTAssertEqual(press(.down), "Today")
        XCTAssertEqual(press(.right), "Calendars")
        XCTAssertEqual(press(.left), "Today")
        XCTAssertEqual(press(.select), today)
        XCTAssertFalse(app.buttons["Today"].exists)
        XCTAssertEqual(press(.up), "Calendars")
        XCTAssertEqual(press(.up), "Back to home")
        XCTAssertEqual(press(.down), "Calendars")
        // The day right below the button, still in this week.
        press(.down)
        for _ in 0..<6 { press(.left) }
        XCTAssertEqual(label, today)
        seen = [today]
        for _ in 0..<4 { seen.append(press(.left)) }
        XCTAssertEqual(Set(seen).count, 5, "\(seen)")
        XCTAssertEqual(press(.right), seen[3])
    }

    func testWeekStopsAtItsEnds() {
        launch("days", "empty", ["-first", "52"])
        for _ in 0..<12 { press(.right) }
        let last = label
        XCTAssertEqual(press(.right), last)
        launch("days", "empty", ["-first", "m12"])
        for _ in 0..<12 { press(.left) }
        let first = label
        XCTAssertEqual(press(.left), first)
        XCTAssertNotEqual(first, last)
    }

    /// The details stay in front until they are closed, and then the same day has focus.
    func testDayDetails() {
        for state in ["normal", "long", "empty"] {
            launch("week", state)
            press(.right)
            let day = press(.right)
            press(.select)
            XCTAssert(app.buttons["Close"].waitForExistence(timeout: 5), "\(state): does not open")
            var seen: Set = [label]
            for _ in 0..<14 { seen.insert(press(.down)) }
            for way in [.left, .right] as [XCUIRemote.Button] { XCTAssertFalse(press(way).contains(day), "\(state): focus leaves the details") }
            for _ in 0..<15 { press(.up) }
            XCTAssertEqual(label, "Close", state)
            print("REACHED details, \(state): \(seen.count) places")
            // Repeated titles, but every event has its own time.
            XCTAssertGreaterThanOrEqual(seen.count, ["normal": 1, "long": 12][state] ?? 1, state)
            XCTAssertEqual(press(.select), day, state)
            press(.select)
            XCTAssert(app.buttons["Close"].waitForExistence(timeout: 5))
            XCTAssertEqual(press(.menu), day, state)
            XCTAssertFalse(app.buttons["Close"].exists, state)
        }
    }

    func testCalendars() {
        launch("week", "normal")
        XCTAssertEqual(press(.up), "Calendars")
        XCTAssertEqual(press(.select), "Family, iCloud, on")
        XCTAssertEqual(press(.select), "Family, iCloud, off")
        XCTAssertEqual(press(.down), "Home, iCloud, on")
        XCTAssertEqual(press(.down), "Work, Gmail, on")
        for way in [.down, .left, .right] as [XCUIRemote.Button] { XCTAssertEqual(press(way), "Work, Gmail, on") }
        press(.select)
        press(.up)
        XCTAssertEqual(press(.select), "Home, iCloud, off")
        // With the last one off there is nothing to show but the way back to this list.
        XCTAssertEqual(press(.menu), "Choose calendars")
        XCTAssertEqual(press(.up), "Back to home")
        XCTAssertEqual(press(.down), "Choose calendars")
        XCTAssertEqual(press(.select), "Family, iCloud, off")
        XCTAssertEqual(press(.select), "Family, iCloud, on")
        XCTAssertEqual(press(.up), "Close")
        XCTAssertEqual(press(.select), "Calendars")
    }

    func testCalendarsWhileTheMacIsAway() {
        launch("week", "normal", ["-away", "YES"])
        press(.up)
        XCTAssertEqual(press(.select), "Close")
        XCTAssertEqual(press(.down), "Family, iCloud, on")
        XCTAssertEqual(press(.select), "Family, iCloud, on")
        XCTAssertEqual(press(.menu), "Calendars")
    }

    func testManyCalendars() {
        launch("days", "long", ["-choosing", "YES"])
        var seen: Set = [label]
        for _ in 0..<17 { seen.insert(press(.down)) }
        XCTAssertEqual(seen.count, 16, "\(seen)")
        for _ in 0..<17 { press(.up) }
        XCTAssertEqual(label, "Close")
    }

    private func launch(_ screen: String, _ state: String, _ more: [String] = []) {
        app.launchArguments = ["-demo", "-busy", "-data", state, "-screen", screen] + more
        app.launch()
        XCTAssert(app.buttons.firstMatch.waitForExistence(timeout: 20))
        usleep(700_000)
    }

    private var label: String {
        let element = app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
        return element.exists ? element.label : ""
    }

    @discardableResult private func press(_ button: XCUIRemote.Button) -> String {
        XCUIRemote.shared.press(button)
        usleep(500_000)
        return label
    }
    func testEarned() { check("earned") }
    func testPeriods() { check("period", from: ["normal"]) }
    func testX() { check("x") }
    func testUsage() { check("usage") }
    func testVision() { check("vision") }
    func testPulls() { check("pulls") }
    func testBackground() { check("background", from: ["normal"]) }

    /// A picture that is no longer in the app, or a photo that is not there, gives way to the first one.
    func testSavedBackgroundThatIsGone() {
        for saved in ["earth", "emerald-lake", "own"] {
            launch("home", "normal", ["-background", saved])
            XCTAssert(label.hasPrefix("Agents need you"), "\(saved): \(label) has focus")
            launch("background", "normal", ["-background", saved])
            XCTAssertEqual(label, saved == "own" ? "Your own photo, Send it from your Mac" : "General")
            XCTAssert(app.staticTexts[saved == "own" ? "Your own photo" : "General"].exists, saved)
        }
        launch("background", "normal", ["-background", "own", "-own", "YES"])
        XCTAssertEqual(label, "Your own photo")
        XCTAssert(app.buttons["In use"].exists)
    }
    func testSent() { check("sent") }
    func testMusic() { check("music", from: ["normal"]) }

    private func check(_ screen: String?, from states: [String] = ["normal", "long", "empty", "broken"], _ more: [String] = [], count: Int? = nil) {
        for state in states {
            app.launchArguments = ["-demo", "-busy", "-data", state] + (screen.map { ["-screen", $0] } ?? []) + more
            app.launch()
            let name = ([screen ?? "home", state] + more).joined(separator: ", ")
            XCTAssert(app.buttons.firstMatch.waitForExistence(timeout: 20), "\(name): no button")
            let all = Set(app.buttons.allElementsBoundByIndex.filter { $0.isEnabled }.map(Self.id))
            if let count { XCTAssertEqual(all.count, count, "\(name): \(all.sorted())") }
            let reached = walk()
            XCTAssertFalse(reached.isEmpty, "\(name): nothing has focus")
            print("REACHED \(name): \(reached.sorted())")
            let missing = all.subtracting(reached)
            XCTAssert(missing.isEmpty, "\(name): cannot reach \(missing.sorted())")
        }
    }

    /// Without digits, because numbers change while the test runs.
    private static func id(_ element: XCUIElement) -> String { element.label.filter { !$0.isNumber } }

    private var focused: String? {
        let element = app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
        return element.exists ? Self.id(element) : nil
    }

    /// Tries all four directions from everything that takes focus.
    private func walk() -> Set<String> {
        var moves: [String: [String]] = [:]
        guard var here = focused else { return [] }
        for _ in 0..<150 {
            let next: XCUIRemote.Button
            let tried = moves[here, default: []].count
            if tried < directions.count {
                next = directions[tried]
            } else if let way = way(from: here, moves) {
                next = way
            } else {
                break
            }
            XCUIRemote.shared.press(next)
            usleep(300_000)
            let there = focused ?? here
            if moves[here, default: []].count < directions.count { moves[here, default: []].append(there) }
            here = there
            if moves[here] == nil { moves[here] = [] }
        }
        return Set(moves.keys)
    }

    /// The first step towards the nearest place that has directions left to try.
    private func way(from start: String, _ moves: [String: [String]]) -> XCUIRemote.Button? {
        var queue: [(String, XCUIRemote.Button?)] = [(start, nil)], seen: Set = [start]
        while !queue.isEmpty {
            let (place, first) = queue.removeFirst()
            if moves[place, default: []].count < directions.count { return first }
            for (index, next) in moves[place, default: []].enumerated() where seen.insert(next).inserted {
                queue.append((next, first ?? directions[index]))
            }
        }
        return nil
    }
}
