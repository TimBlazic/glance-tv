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
