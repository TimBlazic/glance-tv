import Core
import Foundation

extension Locale {
    static let app = Locale(identifier: "en_GB")
}

extension Int {
    var grouped: String { formatted(.number.locale(.app)) }
}

extension [Money] {
    var main: String { first?.formatted() ?? "0" }
    var others: String? { count > 1 ? "and " + dropFirst().map { $0.formatted() }.joined(separator: ", ") : nil }
}

extension LiveGoal {
    var progress: String { now.map { "\(text($0)) of \(text(target))" } ?? "Goal \(text(target))" }
}

extension LiveGoal.Metric {
    var name: String {
        switch self {
        case .mrr: "MRR"
        case .month: "Earned in 30 days"
        case .year: "Earned this year"
        case .subscribers: "Subscribers"
        case .followers: "Followers on X"
        }
    }
}
