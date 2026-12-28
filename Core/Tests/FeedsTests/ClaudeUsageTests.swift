import Core
import Foundation
import Testing
@testable import Feeds

@Suite struct ClaudeUsageTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func usage(_ report: String, status: String = #"{"loggedIn": true}"#) -> ClaudeUsage {
        ClaudeUsage { arguments in Data((arguments.first == "auth" ? status : "{\"type\":\"system\"}\n\(report)\n{\"type\":\"result\"}\n").utf8) }
    }

    @Test func readsTheTwoPlanLimits() async {
        let report = #"{"type":"assistant","usage_report":{"session":{},"rate_limits":{"limits":[{"kind":"session","group":"session","percent":12.6,"resets_at":"2027-01-15T10:00:00Z"},{"kind":"weekly_all","group":"weekly","percent":40,"resets_at":null},{"kind":"weekly_scoped","group":"weekly","percent":7,"resets_at":null}]}}}"#
        let reading = await usage(report).read(now: now)
        guard case .limits(let meters, now) = reading else { Issue.record("\(reading)"); return }
        #expect(meters.map(\.percent) == [13, 40] && meters.map(\.window) == [.fiveHours, .week])
        #expect(meters[0].resets == Date(timeIntervalSince1970: 1_800_007_200))
    }

    @Test func waitsBetweenReadings() async {
        let calls = Calls()
        let usage = ClaudeUsage { arguments in
            guard arguments.first != "auth" else { return Data(#"{"loggedIn": false}"#.utf8) }
            return await calls.next() < 3 ? nil : Data(#"{"usage_report":{"rate_limits":{"limits":[{"kind":"session","percent":5}]}}}"#.utf8)
        }
        #expect(await usage.read(now: now) == .signedOut)
        #expect(await usage.read(now: now + 59) == nil)
        #expect(await usage.read(now: now + 60) == .signedOut)
        #expect(await usage.read(now: now + 179) == nil)
        // Right after signing in, the person does not have to wait.
        #expect(await usage.read(isAsked: true, now: now + 3_501) == .limits([UsageMeter(tool: "Claude", window: .fiveHours, percent: 5)], read: now + 3_501))
        #expect(await usage.read(isAsked: true, now: now + 3_530) == nil)
        #expect(await usage.read(now: now + 4_400) == nil)
        #expect(await usage.read(now: now + 4_401) != nil)
        #expect(await calls.count == 4)
    }

    /// Claude Code sends null when Claude refuses because it was asked too often.
    @Test func keepsTheLastNumbersWhenClaudeRefuses() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let resets = now + 7_200, report = #"{"usage_report":{"rate_limits":{"limits":[{"kind":"session","percent":5,"resets_at":"2027-01-15T10:00:00Z"},{"kind":"weekly_all","percent":40,"resets_at":null}]}}}"#
        let refused = #"{"usage_report":{"rate_limits":{"limits":null,"extra_usage":{}}}}"#
        let first = ClaudeUsage(file: file) { _ in Data(report.utf8) }
        #expect(await first.saved(now: now) == nil)
        _ = await first.read(now: now)

        let restarted = ClaudeUsage(file: file) { Data(($0.first == "auth" ? #"{"loggedIn": true}"# : refused).utf8) }
        var time = now
        // The saved numbers are fresh enough for the first 15 minutes.
        for (wait, next) in [(900, 900), (900, 1_800), (1_800, 3_600), (3_600, 3_600)] as [(TimeInterval, TimeInterval)] {
            #expect(await restarted.read(now: time + wait - 1) == nil)
            time += wait
            #expect(await restarted.read(now: time) == .refused(next: time + next))
        }
        #expect(await restarted.wait(now: time + 299) == time + 300)
        #expect(await restarted.read(isAsked: true, now: time + 299) == nil)
        #expect(await restarted.wait(now: time + 300) == nil)
        #expect(await restarted.read(isAsked: true, now: time + 300) == .refused(next: time + 3_900))
        time = now + 60
        #expect(await restarted.saved(now: time)?.read == now)
        #expect(await restarted.saved(now: time)?.meters.map(\.percent) == [5, 40])
        #expect(await restarted.saved(now: resets)?.meters.map(\.percent) == [40])
        #expect(await restarted.saved(now: now + 7 * 86_400) == nil)

        let signedOut = ClaudeUsage(file: file) { $0.first == "auth" ? Data(#"{"loggedIn": false}"#.utf8) : nil }
        #expect(await signedOut.read(isAsked: true, now: time) == .signedOut)
        #expect(await signedOut.saved(now: time) == nil)
    }

    @Test func asksSoonAgainWhenClaudeCodeFails() async {
        let usage = ClaudeUsage { _ in nil }
        var time = now
        for wait in [0, 60, 120, 300, 900, 900] as [TimeInterval] {
            if wait > 0 { #expect(await usage.read(now: time + wait - 1) == nil) }
            time += wait
            #expect(await usage.read(now: time) == .noAnswer)
        }
        #expect(await usage.read(isAsked: true, now: time + 1) == .noAnswer)
        #expect(await usage.wait(now: time + 1) == nil)
    }

    @Test func survivesASlowAnswer() async {
        let usage = ClaudeUsage { _ in
            try? await Task.sleep(for: .milliseconds(200))
            return Data(#"{"usage_report":{"rate_limits":{"limits":[{"kind":"session","percent":5}]}}}"#.utf8)
        }
        async let first = usage.read(now: now)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(await usage.read(isAsked: true, now: now) == nil)
        #expect(await first == .limits([UsageMeter(tool: "Claude", window: .fiveHours, percent: 5)], read: now))
    }

    @Test func neverAsksAgainWhenItCostSomething() async {
        let usage = ClaudeUsage { _ in Data(#"{"type":"result","num_turns":1,"total_cost_usd":0.01}"#.utf8) }
        #expect(await usage.read(now: now) == .noAnswer)
        #expect(await usage.read(isAsked: true, now: now + 9_000) == nil)
    }

    private actor Calls {
        var count = 0
        func next() -> Int { count += 1; return count }
    }

    @Test func saysWhyThereIsNothing() async {
        let nothing = #"{"type":"assistant","usage_report":{"rate_limits":null}}"#
        #expect(await usage(nothing).read() == .noAnswer)
        #expect(await usage("{}", status: #"{"loggedIn": false}"#).read() == .signedOut)
        #expect(await usage(#"{"usage_report":{"rate_limits":{"limits":[{"kind":"something_new","percent":5}]}}}"#).read() == .noAnswer)
        #expect(await usage("not json", status: "").read() == .noAnswer)
        #expect(await ClaudeUsage(run: nil).read() == .missing)
    }
}
