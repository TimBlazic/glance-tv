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
        #expect(await usage.read(now: now + 1_190) == nil)
        #expect(await usage.read(now: now + 1_200) == .signedOut)
        #expect(await usage.read(now: now + 3_500) == nil)
        // Right after signing in, the person does not have to wait.
        #expect(await usage.read(isAsked: true, now: now + 3_501) == .limits([UsageMeter(tool: "Claude", window: .fiveHours, percent: 5)], read: now + 3_501))
        #expect(await usage.read(isAsked: true, now: now + 3_530) == nil)
        #expect(await usage.read(now: now + 4_000) == nil)
        #expect(await usage.read(now: now + 4_101) != nil)
        #expect(await calls.count == 4)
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
