import Foundation
import Testing
@testable import Core

@Suite struct SnapshotTests {
    @Test func currenciesAreNeverAddedTogether() {
        let sums = Money.totals([
            Money(minorUnits: 100_00, currency: "eur"), Money(minorUnits: 50_00, currency: "USD"), Money(minorUnits: 20_50, currency: "EUR"),
        ])
        #expect(sums == [Money(minorUnits: 120_50, currency: "EUR"), Money(minorUnits: 50_00, currency: "USD")])
    }

    @Test func moneyFollowsItsCurrency() {
        #expect(Money(minorUnits: 4_210_00, currency: "EUR").formatted() == "€4,210")
        #expect(Money(minorUnits: 4_210_00, currency: "USD").formatted() == "$4,210")
        #expect(Money(minorUnits: 4_210, currency: "JPY").formatted() == "¥4,210")
    }

    @Test func newFollowersNeedAWeekOfHistory() {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000), day: TimeInterval = 86_400
        func stats(_ ages: Double...) -> XStats {
            XStats(name: "Ana", handle: "ana", followers: 120, days: ages.map { .init(date: now - $0 * day, followers: 100 - Int($0)) })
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
        let stats = XStats(name: "Ana", handle: "ana", followers: 1, posts: [post("old", age: 2, views: 50), post("new", age: 1, views: 10), post("oldest", age: 3, views: 90)])
        #expect(stats.latestPosts.map(\.id) == ["new", "old", "oldest"])
        #expect(stats.bestPosts(since: .distantPast).map(\.id) == ["oldest", "old", "new"])
        #expect(stats.bestPosts(since: Date(timeIntervalSinceReferenceDate: -2)).map(\.id) == ["old", "new"])
    }

    @Test func anEarlierMonthIsNotThisOne() throws {
        func calendar(_ zone: String) throws -> Calendar {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try #require(TimeZone(identifier: zone))
            return calendar
        }
        let start = try Date("2026-12-31T23:00:00Z", strategy: .iso8601), day: TimeInterval = 86_400
        var stats = XStats(name: "Ana", handle: "ana", followers: 1)
        #expect(stats.month(now: start) == nil)
        stats.month = .init(start: start, views: 5, posts: 1, updated: start)
        // From a Mac in Ljubljana, shown there and on both sides of it.
        for zone in ["Europe/Ljubljana", "America/Los_Angeles", "Pacific/Auckland"] {
            #expect(stats.month(now: start + 15 * day, calendar: try calendar(zone))?.views == 5)
            #expect(stats.month(now: start + 32 * day, calendar: try calendar(zone)) == nil)
        }
        #expect(stats.month(now: start + 31 * day, calendar: try calendar("Europe/Ljubljana")) == nil)
    }

    @Test func snapshotSurvivesEncoding() throws {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let snapshot = Snapshot(
            made: now,
            agents: .connected(updated: now, Agents(questions: [.init(id: "1", text: "Ready?", project: "shop", tool: "Claude", asked: now)])),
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

    @Test func readsOnlyLinksItCanPlay() {
        #expect(SentLink.Target("https://www.youtube.com/watch?v=abc_DEF-123&t=4") == .video("abc_DEF-123"))
        #expect(SentLink.Target(" https://youtu.be/abc?si=x ") == .video("abc"))
        #expect(SentLink.Target("https://youtube.com/shorts/abc") == .video("abc"))
        #expect(SentLink.Target("https://music.apple.com/si/album/name/123?i=456") == .song("456"))
        #expect(SentLink.Target("https://music.apple.com/si/album/name/123") == .album("123"))
        #expect(SentLink.Target("https://music.apple.com/us/playlist/name/pl.u-abc") == .playlist("pl.u-abc"))
        for bad in ["", "abc", "https://example.com/watch?v=abc", "file:///etc/passwd", "https://youtu.be/a%2F..%2Fb", "https://youtube.com/watch"] {
            #expect(SentLink.Target(bad) == nil, "\(bad)")
        }
    }

    @Test func aFailedReadKeepsWhatWasThere() {
        let source = Source<Int>.connected(updated: .distantPast, 4).failed("No answer")
        #expect(source.value == 4 && source.updated == .distantPast && source.problem == "No answer")
        #expect(source.failed("Again").value == 4)
    }
}
