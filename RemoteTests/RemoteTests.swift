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

    /// Goes round the home screen, opens everything and expects to come back to the same place.
    func testHomeOpensAndReturns() {
        app.launchArguments = ["-demo", "-busy"]
        app.launch()
        XCTAssert(app.buttons.firstMatch.waitForExistence(timeout: 20))
        for step in [nil, .right, .right, .right, .down, .left, .up, .up, .left, .left] as [XCUIRemote.Button?] {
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
        }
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
    func testBackground() { check("background", from: ["normal"]) }
    func testSent() { check("sent") }
    func testMusic() { check("music", from: ["normal"]) }

    private func check(_ screen: String?, from states: [String] = ["normal", "long", "empty", "broken"]) {
        for state in states {
            app.launchArguments = ["-demo", "-busy", "-data", state] + (screen.map { ["-screen", $0] } ?? [])
            app.launch()
            let name = "\(screen ?? "home"), \(state)"
            XCTAssert(app.buttons.firstMatch.waitForExistence(timeout: 20), "\(name): no button")
            let all = Set(app.buttons.allElementsBoundByIndex.filter { $0.isEnabled }.map(Self.id))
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
