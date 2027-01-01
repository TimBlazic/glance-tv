import Foundation

public struct Earnings: Codable, Equatable, Sendable {
    public struct Period: Codable, Equatable, Sendable {
        /// A month is the last 30 days.
        public enum Kind: String, Codable, CaseIterable, Sendable { case week, month, quarter, year }

        public var kind: Kind
        public var start: Date
        /// One amount per currency.
        public var total: [Money]
        public var before: [Money]
        /// One bar per day, week or calendar month, in the first currency of the total.
        public var bars: [Int]

        public init(kind: Kind, start: Date, total: [Money], before: [Money], bars: [Int]) {
            self.kind = kind
            self.start = start
            self.total = total
            self.before = before
            self.bars = bars
        }
    }

    public struct Payment: Codable, Equatable, Identifiable, Sendable {
        public var id: String
        public var date: Date
        public var amount: Money

        public init(id: String, date: Date, amount: Money) {
            self.id = id
            self.date = date
            self.amount = amount
        }
    }

    public var periods: [Period]
    public var recurring: [Money]
    public var subscribers: Int
    public var latest: [Payment]

    public init(periods: [Period], recurring: [Money], subscribers: Int, latest: [Payment]) {
        self.periods = periods
        self.recurring = recurring
        self.subscribers = subscribers
        self.latest = latest
    }

    public var month: [Money] { self[.month]?.total ?? [] }
    public subscript(kind: Period.Kind) -> Period? { periods.first { $0.kind == kind } }
}
