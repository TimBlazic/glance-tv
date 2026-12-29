import Foundation
import Testing
@testable import Core

@Suite struct LiveGoalTests {
    private let start = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 1))!

    private func money(_ amount: Int, _ currency: String = "EUR") -> Money { Money(minorUnits: amount, currency: currency) }

    private func filled(_ goal: LiveGoal, year: Int = 2027, isConnected: Bool = true) throws -> LiveGoal {
        var snapshot = Snapshot(made: start, vision: .connected(updated: start, Vision(year: year, goals: [.init(picture: Photo(id: "a"), live: goal)])))
        if isConnected {
            snapshot.earnings = .connected(updated: start, Earnings(
                periods: [.init(kind: .month, start: start, total: [money(90_050)], before: [], bars: []), .init(kind: .year, start: start, total: [money(1_200_000), money(30_000, "USD")], before: [], bars: [])],
                recurring: [money(186_099), money(5_000, "JPY")], subscribers: 62, latest: []
            ))
            snapshot.x = .connected(updated: start, XStats(name: "Ana", handle: "ana", followers: 2_431))
        }
        snapshot.updateGoals()
        return try #require(snapshot.vision.value?.goals.first?.live)
    }

    @Test func takesTheNumberFromItsSource() throws {
        #expect(try filled(.init(metric: .mrr, target: 5_000)).now == 1_860)
        #expect(try filled(.init(metric: .mrr, currency: "JPY")).now == 5_000)
        #expect(try filled(.init(metric: .mrr, currency: "USD")).now == 0)
        #expect(try filled(.init(metric: .month)).now == 900)
        #expect(try filled(.init(metric: .year, currency: "USD")).now == 300)
        #expect(try filled(.init(metric: .subscribers)).now == 62)
        #expect(try filled(.init(metric: .followers)).now == 2_431)
    }

    @Test func saysNothingWithoutItsSourceOrInAnotherYear() throws {
        for metric in LiveGoal.Metric.allCases { #expect(try filled(.init(metric: metric), isConnected: false).now == nil) }
        #expect(try filled(.init(metric: .year), year: 2028).now == nil)
    }

    @Test func showsAmountsAndShare() throws {
        let goal = try filled(.init(metric: .mrr, target: 3_720))
        #expect(goal.text(1_860) == "€1,860" && goal.share == 0.5)
        #expect(try filled(.init(metric: .followers, target: 1_000)).share == 1)
        #expect(LiveGoal(metric: .followers).share == 0)
        #expect(try filled(.init(metric: .mrr, currency: "JPY")).text(5_000) == "¥5,000")
    }

    @Test func goalsSavedBeforeStillOpen() throws {
        let saved = Data(#"{"id":"E621E1F8-C36C-495A-93FC-0C247A3E6E5F","picture":{"id":"a"},"title":"Summit","note":"","done":3,"total":8}"#.utf8)
        let goal = try JSONDecoder().decode(Vision.Goal.self, from: saved)
        #expect(goal.done == 3 && goal.live == nil)
    }
}
