import Foundation

/// Something that just happened and is worth a banner on the TV.
public enum News: Equatable, Identifiable, Sendable {
    case question(Agents.Question)
    case payment(Earnings.Payment)

    public var id: String {
        switch self {
        case .question(let question): "question \(question.id) \(question.text)"
        case .payment(let payment): "payment \(payment.id)"
        }
    }

    /// What is in the new snapshot but was not in the one before. A source that was just connected brings nothing new.
    static func new(from old: Snapshot, to new: Snapshot) -> [News] {
        var news: [News] = []
        if let before = old.agents.value, let now = new.agents.value {
            let known = Set(before.questions.filter { !$0.isGuess }.map { News.question($0).id })
            // The list has a limit, so an old question can come back when another one is answered.
            let recent = now.questions.filter { !$0.isGuess && $0.asked > old.made - 60 }
            news += recent.map(News.question).filter { !known.contains($0.id) }
        }
        if let before = old.earnings.value, let now = new.earnings.value {
            let known = Set(before.latest.map(\.id)), last = before.latest.map(\.date).max() ?? .distantPast
            news += now.latest.filter { !known.contains($0.id) && $0.date >= last }.sorted { $0.date < $1.date }.map(News.payment)
        }
        return news
    }
}
