import Core
import Foundation
import Testing
@testable import Feeds

@Suite struct StripeFeedTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private func day(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func item(_ amount: Int, every interval: String = "month", count: Int = 1, quantity: Int = 1, metered: Bool = false, discounts: [[String: Any]] = []) -> [String: Any] {
        ["quantity": quantity, "discounts": discounts, "price": ["unit_amount": amount, "recurring": ["interval": interval, "interval_count": count, "usage_type": metered ? "metered" : "licensed"]]]
    }

    private func subscription(_ items: [[String: Any]], currency: String = "eur", status: String = "active", discounts: [[String: Any]] = [], paused: Bool = false) -> (JSON, [JSON]) {
        var raw: [String: Any] = ["status": status, "currency": currency, "discounts": discounts]
        if paused { raw["pause_collection"] = ["behavior": "void"] }
        return (JSON(raw), items.map(JSON.init))
    }

    private func recurring(_ subscriptions: (JSON, [JSON])..., coupons: [String: JSON] = [:]) -> [Money] {
        StripeFeed.recurring(subscriptions, coupons: coupons, now: day(2030, 5, 10)).amounts
    }

    private func off(_ coupon: [String: Any]) -> [String: Any] { ["source": ["coupon": coupon]] }

    @Test func recurringCountsIntervalsAndQuantity() {
        #expect(recurring(subscription([item(2_000, quantity: 3)])) == [Money(minorUnits: 6_000, currency: "EUR")])
        #expect(recurring(subscription([item(12_000, every: "year")])) == [Money(minorUnits: 1_000, currency: "EUR")])
        #expect(recurring(subscription([item(9_000, count: 3)])) == [Money(minorUnits: 3_000, currency: "EUR")])
        #expect(recurring(subscription([item(1_000), item(500, metered: true)])) == [Money(minorUnits: 1_000, currency: "EUR")])
    }

    @Test func recurringTakesOffWhatKeepsRepeating() {
        #expect(recurring(subscription([item(2_000)], discounts: [off(["percent_off": 25, "duration": "forever"])])) == [Money(minorUnits: 1_500, currency: "EUR")])
        #expect(recurring(subscription([item(2_000)], discounts: [off(["percent_off": 25, "duration": "once"])])) == [Money(minorUnits: 2_000, currency: "EUR")])
        #expect(recurring(subscription([item(12_000, every: "year")], discounts: [off(["amount_off": 1_200, "currency": "eur", "duration": "forever"])])) == [Money(minorUnits: 900, currency: "EUR")])
        let named = subscription([item(2_000, discounts: [["source": ["coupon": "HALF"]]])])
        #expect(recurring(named, coupons: ["HALF": JSON(["percent_off": 50, "duration": "repeating"])]) == [Money(minorUnits: 1_000, currency: "EUR")])
        var ended = off(["percent_off": 50, "duration": "repeating"])
        ended["end"] = Int(day(2030, 5, 1).timeIntervalSince1970)
        #expect(recurring(subscription([item(2_000)], discounts: [ended])) == [Money(minorUnits: 2_000, currency: "EUR")])
    }

    @Test func recurringLeavesOutTheRestAndKeepsCurrenciesApart() {
        let sums = recurring(
            subscription([item(1_000)]), subscription([item(1_000)]), subscription([item(9_000)], currency: "usd"),
            subscription([item(5_000)], status: "trialing"), subscription([item(5_000)], paused: true)
        )
        #expect(sums == [Money(minorUnits: 2_000, currency: "EUR"), Money(minorUnits: 9_000, currency: "USD")])
    }

    @Test func amountsFollowStripesOwnUnits() {
        #expect(StripeFeed.money(500, "jpy") == Money(minorUnits: 500, currency: "JPY"))
        #expect(StripeFeed.money(500, "eur").formatted() == "€5")
        #expect(StripeFeed.money(500_00, "isk").formatted() == Money(minorUnits: 500, currency: "ISK").formatted())
    }

    @Test func periodsCompareWithTheSamePointBefore() {
        let now = day(2030, 5, 10, 12)
        func paid(_ date: Date, _ amount: Int, _ currency: String = "EUR") -> (date: Date, amount: Money) { (date, Money(minorUnits: amount, currency: currency)) }
        let periods = Periods.all([
            paid(day(2030, 5, 10, 9), 100), paid(day(2030, 5, 1), 10), paid(day(2030, 5, 2), 7, "USD"),
            paid(day(2030, 4, 3), 40), paid(day(2030, 4, 20), 1_000), paid(day(2029, 5, 1), 5),
        ], first: "EUR", now: now, calendar: calendar)
        let earnings = Earnings(periods: periods, recurring: [], subscribers: 0, latest: [])
        #expect(earnings.month == [Money(minorUnits: 1_110, currency: "EUR"), Money(minorUnits: 7, currency: "USD")])
        #expect(earnings[.month]?.before == [Money(minorUnits: 40, currency: "EUR")])
        #expect(earnings[.month]?.start == day(2030, 4, 11) && earnings[.month]?.bars.count == 30)
        #expect(earnings[.month]?.bars[9] == 1_000 && earnings[.month]?.bars[20] == 10 && earnings[.month]?.bars[29] == 100)
        #expect(earnings[.week]?.bars == [0, 0, 0, 0, 0, 0, 100])
        #expect(earnings[.year]?.bars.count == 12 && earnings[.year]?.bars[3] == 1_040)
        #expect(earnings[.year]?.before == [Money(minorUnits: 5, currency: "EUR")])
        #expect(earnings[.quarter]?.total.first == Money(minorUnits: 1_150, currency: "EUR"))
    }

    @Test func readsAllPagesAndCountsOnlyWhatWasEarned() async throws {
        let now = day(2030, 5, 10, 12), today = Int(day(2030, 5, 10, 8).timeIntervalSince1970)
        func row(_ id: String, _ type: String, _ net: Int) -> [String: Any] { ["id": id, "type": type, "created": today, "net": net, "currency": "eur"] }
        let pages: [[[String: Any]]] = [[row("1", "charge", 900), row("2", "payout", -5_000)], [row("3", "refund", -100)]]
        nonisolated(unsafe) let answer = pages
        let server = FakeServer([
            "/v1/balance_transactions": { $0.value("starting_after") == nil ? (200, ["data": answer[0], "has_more": true]) : (200, ["data": answer[1], "has_more": false]) },
            "/v1/subscriptions": { _ in (200, ["data": [Any](), "has_more": false]) },
            "/v1/coupons": { _ in (200, ["data": [Any](), "has_more": false]) },
        ])
        let feed = StripeFeed(key: "rk_test_x", fetch: server.fetch)
        let earnings = try await feed.read(now: now, calendar: calendar)
        #expect(earnings.month == [Money(minorUnits: 800, currency: "EUR")])
        #expect(earnings.latest.map(\.id) == ["1"])
        #expect(try await feed.read(now: now, calendar: calendar).month == earnings.month)
        #expect(server.requests.allSatisfy { ($0.httpMethod ?? "GET") == "GET" && $0.value(forHTTPHeaderField: "Authorization") == "Bearer rk_test_x" })
    }

    @Test func saysWhyItWasRefused() async {
        let server = FakeServer(["/v1/subscriptions": { _ in (401, [String: Any]()) }, "/v1/coupons": { _ in (401, [String: Any]()) }, "/v1/balance_transactions": { _ in (401, [String: Any]()) }])
        await #expect(throws: FeedError.refused("Stripe does not accept this key")) { try await StripeFeed(key: "rk_test_x", fetch: server.fetch).read() }
    }

    @Test func namesThePermissionThatIsMissing() async {
        let empty: FakeServer.Answer = { _ in (200, ["data": [Any](), "has_more": false]) }
        for (path, name) in [("balance_transactions", "Balance transaction sources"), ("subscriptions", "Subscriptions"), ("coupons", "Coupons")] {
            var answers = ["/v1/balance_transactions": empty, "/v1/subscriptions": empty, "/v1/coupons": empty]
            answers["/v1/\(path)"] = { _ in (403, [String: Any]()) }
            let server = FakeServer(answers)
            await #expect(throws: FeedError.refused("Set \(name) to Read for this key")) { try await StripeFeed(key: "rk_test_x", fetch: server.fetch).read() }
        }
    }

    @Test func onlyRestrictedKeysAreAccepted() {
        #expect(StripeFeed.accepts("rk_live_abc123"))
        for key in ["sk_live_abc123", "pk_live_abc123", "rk_live_", "rk_live_a b", ""] { #expect(!StripeFeed.accepts(key), "\(key)") }
    }
}
