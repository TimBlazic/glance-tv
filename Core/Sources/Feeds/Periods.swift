import Core
import Foundation

/// Sorts payments into the ranges that the TV offers, each next to the same stretch of time before it.
enum Periods {
    static func all(_ payments: [(date: Date, amount: Money)], first: String?, now: Date, calendar: Calendar) -> [Earnings.Period] {
        Earnings.Period.Kind.allCases.map { kind in
            let (start, end, step) = range(kind, now: now, calendar: calendar)
            let before = earlier(kind, start, calendar)
            // Compares with the same point in the range before, not with all of it.
            let until = min(earlier(kind, now, calendar), start)
            func total(_ from: Date, _ to: Date) -> [Money] {
                sorted(Money.totals(payments.filter { $0.date >= from && $0.date < to }.map(\.amount)), first)
            }
            let sums = total(start, .distantFuture)
            var edges = [start]
            while let next = calendar.date(byAdding: step, value: edges.count, to: start), next < end { edges.append(next) }
            var bars = Array(repeating: 0, count: edges.count)
            for payment in payments where payment.date >= start && payment.amount.currency == sums.first?.currency {
                if let bar = edges.lastIndex(where: { $0 <= payment.date }) { bars[bar] += payment.amount.minorUnits }
            }
            return .init(kind: kind, start: start, total: sums, before: total(before, until), bars: bars)
        }
    }

    static func earliest(now: Date, calendar: Calendar) -> Date {
        Earnings.Period.Kind.allCases.map { earlier($0, range($0, now: now, calendar: calendar).start, calendar) }.min()!
    }

    private static func sorted(_ sums: [Money], _ first: String?) -> [Money] {
        sums.sorted { ($0.currency == first ? 0 : 1, $0.currency) < ($1.currency == first ? 0 : 1, $1.currency) }
    }

    private static func range(_ kind: Earnings.Period.Kind, now: Date, calendar: Calendar) -> (start: Date, end: Date, step: Calendar.Component) {
        let today = calendar.startOfDay(for: now), tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        switch kind {
        case .week: return (calendar.date(byAdding: .day, value: -6, to: today)!, tomorrow, .day)
        case .month:
            let month = calendar.dateInterval(of: .month, for: now)!
            return (month.start, month.end, .day)
        case .quarter: return (calendar.date(byAdding: .month, value: -3, to: tomorrow)!, tomorrow, .weekOfYear)
        case .year:
            let year = calendar.dateInterval(of: .year, for: now)!
            return (year.start, year.end, .month)
        }
    }

    private static func earlier(_ kind: Earnings.Period.Kind, _ date: Date, _ calendar: Calendar) -> Date {
        switch kind {
        case .week: calendar.date(byAdding: .day, value: -7, to: date)!
        case .month: calendar.date(byAdding: .month, value: -1, to: date)!
        case .quarter: calendar.date(byAdding: .month, value: -3, to: date)!
        case .year: calendar.date(byAdding: .year, value: -1, to: date)!
        }
    }
}
