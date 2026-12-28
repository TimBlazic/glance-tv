import Foundation
import Testing
@testable import Core

@Suite struct SnapshotTests {
    @Test func currenciesAreNeverAddedTogether() {
        let earnings = Earnings(month: [
            Money(minorUnits: 100_00, currency: "eur"), Money(minorUnits: 50_00, currency: "USD"), Money(minorUnits: 20_50, currency: "EUR"),
        ], recurring: [])
        #expect(earnings.month == [Money(minorUnits: 120_50, currency: "EUR"), Money(minorUnits: 50_00, currency: "USD")])
    }

    @Test func moneyFollowsItsCurrency() {
        #expect(Money(minorUnits: 4_210_00, currency: "EUR").formatted() == "€4,210")
        #expect(Money(minorUnits: 4_210_00, currency: "USD").formatted() == "$4,210")
        #expect(Money(minorUnits: 4_210, currency: "JPY").formatted() == "¥4,210")
    }

    @Test func newFollowersNeedAWeekOfHistory() {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000), day: TimeInterval = 86_400
        func stats(_ ages: Double...) -> XStats {
            XStats(followers: 120, days: ages.map { .init(date: now - $0 * day, followers: 100 - Int($0)) })
        }
        #expect(stats().newThisWeek(now: now) == nil)
        #expect(stats(3, 1).newThisWeek(now: now) == nil)
        #expect(stats(40).newThisWeek(now: now) == nil)
        #expect(stats(9, 8, 1).newThisWeek(now: now) == 28)
    }

    @Test func postsSortByDateAndByViews() {
        func post(_ id: String, age: Double, views: Int) -> XStats.Post {
            .init(id: id, text: "", date: Date(timeIntervalSinceReferenceDate: -age), views: views, likes: 0, reposts: 0, replies: 0)
        }
        let stats = XStats(followers: 1, posts: [post("old", age: 2, views: 50), post("new", age: 1, views: 10), post("oldest", age: 3, views: 90)])
        #expect(stats.latestPosts.map(\.id) == ["new", "old", "oldest"])
        #expect(stats.bestPosts.map(\.id) == ["oldest", "old", "new"])
    }

    @Test func snapshotSurvivesEncoding() throws {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let snapshot = Snapshot(
            made: now,
            agents: .connected(updated: now, Agents(questions: [.init(id: "1", text: "Ready?", project: "shop", tool: "Claude", asked: now)], working: 2)),
            calendar: .connected(updated: now, [CalendarEvent(id: "1", title: "Lunch", start: now, origin: .apple)])
        )
        let decoded = try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(decoded == snapshot)
        #expect(decoded.x == .notConnected)
    }

    @Test func cacheRefusesASnapshotThatIsTooBig() throws {
        let suite = "tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let cache = SnapshotCache(defaults: defaults)
        let small = Snapshot(made: Date(timeIntervalSinceReferenceDate: 0), firstName: "Ana")
        #expect(cache.save(small))
        #expect(!cache.save(Snapshot(made: .now, firstName: String(repeating: "a", count: SnapshotCache.limit))))
        #expect(cache.load() == small)
    }

    @Test func picturesAreCheckedAndCannotLeaveTheirFolder() throws {
        let store = PictureStore(folder: URL.temporaryDirectory.appending(path: UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: store.folder) }
        let data = Data("picture".utf8), picture = Photo(contents: data)
        #expect(store.missing(from: [picture]) == [picture])
        #expect(throws: LinkError.self) { try store.save(Data("other".utf8), as: picture) }
        try store.save(data, as: picture)
        #expect(store.missing(from: [picture]).isEmpty)
        #expect(store.missing(from: [Photo(id: "../../secret")]).isEmpty)
        #expect(store.url(for: Photo(id: "../../secret")) == nil)
    }
}
