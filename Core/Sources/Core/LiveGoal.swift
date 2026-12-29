import Foundation

/// Links a goal to a number that Glance reads anyway, so that its progress updates itself.
public struct LiveGoal: Codable, Equatable, Sendable {
    public enum Metric: String, Codable, CaseIterable, Sendable {
        case mrr, month, year, subscribers, followers

        public var isMoney: Bool { [.mrr, .month, .year].contains(self) }
    }

    public var metric: Metric
    /// In whole units of the currency for money.
    public var target: Int
    /// Nil for the main one.
    public var currency: String?
    /// Nil while the source has nothing to say.
    public private(set) var now: Int?
    /// The currency that the number was read in.
    public private(set) var unit: String?

    public init(metric: Metric, target: Int = 0, currency: String? = nil) {
        self.metric = metric
        self.target = target
        self.currency = currency
    }

    public var share: Double { target > 0 ? min(1, max(0, Double(now ?? 0) / Double(target))) : 0 }

    public mutating func update(from snapshot: Snapshot, year: Int, calendar: Calendar = .current) {
        (now, unit) = (nil, nil)
        let earnings = snapshot.earnings.value
        let amounts: [Money]?
        switch metric {
        case .subscribers: return now = earnings?.subscribers
        case .followers: return now = snapshot.x.value?.followers
        case .mrr: amounts = earnings?.recurring
        case .month: amounts = earnings.map(\.month)
        case .year:
            // A board for next year does not start with what this year earned.
            amounts = earnings?[.year].flatMap { calendar.component(.year, from: $0.start) == year ? $0.total : nil }
        }
        guard let amounts else { return }
        unit = currency ?? amounts.first?.currency
        let units = amounts.first { $0.currency == unit }?.minorUnits ?? 0
        now = Int((Double(units) / pow(10, Double(Money.digits(of: unit ?? "EUR")))).rounded(.down))
    }

    /// Such as €1,860 or 2,431.
    public func text(_ amount: Int) -> String {
        if metric.isMoney, let unit = unit ?? currency {
            return Money(minorUnits: amount * Int(pow(10, Double(Money.digits(of: unit)))), currency: unit).formatted()
        }
        return amount.formatted(.number.locale(Locale(identifier: "en_GB")))
    }
}

extension Snapshot {
    /// Fills in the numbers that goals are linked to.
    public mutating func updateGoals(calendar: Calendar = .current) {
        guard case .connected(let updated, var vision) = vision else { return }
        for index in vision.goals.indices { vision.goals[index].live?.update(from: self, year: vision.year, calendar: calendar) }
        self.vision = .connected(updated: updated, vision)
    }
}
