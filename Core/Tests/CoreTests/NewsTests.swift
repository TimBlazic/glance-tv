import Foundation
import Testing
@testable import Core

@Suite struct NewsTests {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func question(_ id: String, _ text: String, isGuess: Bool = false) -> Agents.Question {
        .init(id: id, text: text, project: "shop", tool: "Claude", asked: now, isGuess: isGuess)
    }

    private func payment(_ id: String, _ age: TimeInterval) -> Earnings.Payment { .init(id: id, date: now - age, amount: Money(minorUnits: 500, currency: "EUR")) }

    private func snapshot(_ questions: [Agents.Question]? = nil, _ payments: [Earnings.Payment]? = nil) -> Snapshot {
        Snapshot(
            made: now, agents: questions.map { .connected(updated: now, Agents(questions: $0)) } ?? .notConnected,
            earnings: payments.map { .connected(updated: now, Earnings(periods: [], recurring: [], subscribers: 0, latest: $0)) } ?? .notConnected
        )
    }

    @Test func onlyNewQuestionsAlert() {
        let old = snapshot([question("1", "Publish it?"), question("2", "It went quiet", isGuess: true)])
        #expect(News.new(from: old, to: old).isEmpty)
        #expect(News.new(from: old, to: snapshot([question("1", "Publish it?"), question("1", "And now?")])) == [.question(question("1", "And now?"))])
        #expect(News.new(from: old, to: snapshot([question("3", "It went quiet", isGuess: true)])).isEmpty)
        #expect(News.new(from: old, to: snapshot([question("2", "Which one?")])).count == 1)
    }

    @Test func anOldQuestionThatComesBackIsQuiet() {
        var old = question("4", "Still there?")
        old.asked = now - 3_600
        #expect(News.new(from: snapshot([]), to: snapshot([old])).isEmpty)
    }

    @Test func newPaymentsAlertOldestFirst() {
        let old = snapshot(nil, [payment("b", 50), payment("a", 90)])
        #expect(News.new(from: old, to: snapshot(nil, [payment("d", 10), payment("c", 20), payment("b", 50)])) == [.payment(payment("c", 20)), .payment(payment("d", 10))])
        #expect(News.new(from: old, to: snapshot(nil, [payment("b", 50), payment("older", 100)])).isEmpty)
        #expect(News.new(from: snapshot(nil, []), to: snapshot(nil, [payment("first", 1)])).count == 1)
    }

    @Test func aSourceThatWasJustConnectedIsQuiet() {
        let full = snapshot([question("1", "Publish it?")], [payment("a", 1)])
        #expect(News.new(from: snapshot(), to: full).isEmpty)
        #expect(News.new(from: full, to: snapshot()).isEmpty)
    }
}
