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
    func testWeek() { check("week") }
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
