import Core
import Foundation

/// Reads subscriptions and the balance with a restricted key that can only read.
public actor StripeFeed {
    struct Transaction: Equatable {
        var id: String, type: String, date: Date, net: Money
    }

    private static let version = "2026-09-30.endive"
    private let key: String
    private let fetch: Fetch
    private var transactions: [String: Transaction] = [:]
    private var readFrom: Date?

    public init(key: String, fetch: @escaping Fetch = HTTP.fetch) {
        self.key = key
        self.fetch = fetch
    }

    /// Full keys can move money, and this app has no use for one.
    public static func accepts(_ key: String) -> Bool { key.wholeMatch(of: /rk_(live|test)_[A-Za-z0-9]+/) != nil }

    public func read(now: Date = .now, calendar: Calendar = .current) async throws -> Earnings {
        let start = Periods.earliest(now: now, calendar: calendar)
        // Older transactions no longer change, so only the last days are read again.
        let newest = transactions.values.map(\.date).max()
        let from = readFrom == start ? max(start, (newest ?? start) - 3 * 86_400) : start
        async let rows = list("balance_transactions", [("created[gte]", String(Int(from.timeIntervalSince1970)))])
        let expand = [("expand[]", "data.discounts"), ("expand[]", "data.items.data.discounts")]
        async let active = list("subscriptions", [("status", "active")] + expand)
        async let late = list("subscriptions", [("status", "past_due")] + expand)
        async let coupons = list("coupons", [])

        for row in try await rows {
            guard let id = row.id.string, let type = row.type.string, let date = row.created.date, let net = row.net.int, let currency = row.currency.string else { continue }
            transactions[id] = Transaction(id: id, type: type, date: date, net: Self.money(Double(net), currency))
        }
        transactions = transactions.filter { $0.value.date >= start }
        readFrom = start

        var subscriptions: [(JSON, [JSON])] = []
        for subscription in try await active + late {
            var items = subscription.items.data.list
            if subscription.items.has_more.bool, let id = subscription.id.string {
                items = try await list("subscription_items", [("subscription", id), ("expand[]", "data.discounts")])
            }
            subscriptions.append((subscription, items))
        }
        let known = Dictionary(try await coupons.compactMap { coupon in coupon.id.string.map { ($0, coupon) } }) { $1 }
        let recurring = Self.recurring(subscriptions, coupons: known, now: now)
        let all = Array(transactions.values)
        return Earnings(
            periods: Periods.all(all.filter { Self.earned.contains($0.type) }.map { ($0.date, $0.net) }, first: recurring.amounts.first?.currency, now: now, calendar: calendar),
            recurring: recurring.amounts,
            subscribers: recurring.customers,
            latest: all.filter { ["charge", "payment"].contains($0.type) && $0.net.minorUnits > 0 }
                .sorted { $0.date > $1.date }.prefix(5).map { .init(id: $0.id, date: $0.date, amount: $0.net) }
        )
    }

    // What customers paid and what came off it. Payouts, top-ups and transfers only move money.
    private static let earned: Set = [
        "charge", "payment", "refund", "payment_refund", "refund_failure", "payment_failure_refund", "payment_reversal",
        "adjustment", "stripe_fee", "stripe_fx_fee", "tax_fee",
    ]

    private static let perMonth = ["day": 365.0 / 12, "week": 365.0 / 84, "month": 1, "year": 1.0 / 12]

    /// What comes back every month before tax. Trials and metered prices are left out.
    static func recurring(_ subscriptions: [(JSON, [JSON])], coupons: [String: JSON], now: Date) -> (amounts: [Money], customers: Int) {
        var totals: [String: (sum: Double, payers: Int)] = [:]
        for (subscription, items) in subscriptions {
            guard ["active", "past_due"].contains(subscription.status.string), !subscription.pause_collection.exists,
                  let currency = subscription.currency.string else { continue }
            var sum = 0.0, months = 1.0
            for item in items {
                let price = item.price, every = price.recurring
                guard let interval = every.interval.string.flatMap({ perMonth[$0] }), every.usage_type.string != "metered",
                      let unit = price.unit_amount.number ?? price.unit_amount_decimal.string.flatMap(Double.init) else { continue }
                months = interval / (every.interval_count.number ?? 1)
                sum += discounted(unit * (item.quantity.number ?? 1) * months, months, item.discounts, coupons, currency, now)
            }
            sum = discounted(sum, months, subscription.discounts, coupons, currency, now)
            guard sum > 0 else { continue }
            totals[currency, default: (0, 0)].sum += sum
            totals[currency]?.payers += 1
        }
        // Amounts in different currencies do not compare, so the one most customers pay in leads.
        let sorted = totals.sorted { ($0.value.payers, $1.key) > ($1.value.payers, $0.key) }
        return (sorted.map { money($0.value.sum, $0.key) }, totals.values.reduce(0) { $0 + $1.payers })
    }

    private static func discounted(_ amount: Double, _ months: Double, _ discounts: JSON, _ coupons: [String: JSON], _ currency: String, _ now: Date) -> Double {
        var amount = amount
        for discount in discounts.list {
            if let end = discount.end.date, end < now { continue }
            let link = discount.source.coupon
            // A one-time discount does not change what recurs.
            let coupon = link.string.map { coupons[$0] ?? JSON(nil) } ?? link
            guard coupon.exists, coupon.duration.string != "once" else { continue }
            if let percent = coupon.percent_off.number { amount *= 1 - percent / 100 }
            else if let off = coupon.amount_off.number, coupon.currency.string == currency { amount -= off * months }
        }
        return max(0, amount)
    }

    /// Stripe has its own idea of the smallest unit for some currencies.
    static func money(_ amount: Double, _ currency: String) -> Money {
        let code = currency.uppercased()
        let digits = if ["BIF", "CLP", "DJF", "GNF", "JPY", "KMF", "KRW", "MGA", "PYG", "RWF", "VND", "VUV", "XAF", "XOF", "XPF"].contains(code) { 0 }
            else if ["BHD", "JOD", "KWD", "OMR", "TND"].contains(code) { 3 } else { 2 }
        return Money(minorUnits: Int((amount * pow(10, Double(Money.digits(of: code) - digits))).rounded()), currency: code)
    }

    private func list(_ path: String, _ query: [(String, String)]) async throws -> [JSON] {
        var rows: [JSON] = []
        while true {
            var url = URLComponents(string: "https://api.stripe.com/v1/\(path)")!
            url.queryItems = (query + [("limit", "100")] + (rows.last?.id.string.map { [("starting_after", $0)] } ?? [])).map { URLQueryItem(name: $0, value: $1) }
            var request = URLRequest(url: url.url!)
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            request.setValue(Self.version, forHTTPHeaderField: "Stripe-Version")
            let (data, response) = try await fetch(request)
            guard response.statusCode == 200, let body = JSON(data: data), let page = body.data.array else { throw Self.problem(response.statusCode, path) }
            rows += page
            if !body.has_more.bool || page.isEmpty { return rows }
        }
    }

    /// What Stripe calls them on the page where the key is made.
    private static let permissions = [
        "balance_transactions": "Balance transaction sources", "subscriptions": "Subscriptions", "subscription_items": "Subscriptions", "coupons": "Coupons",
    ]

    private static func problem(_ status: Int, _ path: String) -> FeedError {
        switch status {
        case 401: .refused("Stripe does not accept this key")
        case 403: .refused("Set \(permissions[path] ?? path) to Read for this key")
        case 429: .refused("Stripe asked to slow down")
        default: .refused("Stripe answered with an error (\(status))")
        }
    }
}
