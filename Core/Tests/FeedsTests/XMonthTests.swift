import Core
import Foundation
import Synchronization
import Testing
@testable import Feeds

/// A made-up X that knows its posts and adds up what it charges: every profile and post once per UTC day.
private final class FakeX: Sendable {
    struct Post { var id: String, date: Date, views: Int }
    struct State {
        var posts: [Post], now = Date.distantPast
        var charged: Set<String> = [], cost = 0, profiles = 0
        var requests: [URLComponents] = []
        /// Thrown instead of an answer, after the charge.
        var failure: FeedError?
    }
    let state: Mutex<State>

    init(_ posts: [Post]) { state = Mutex(State(posts: posts)) }

    var cost: Int { state.withLock { $0.cost } }
    var timelines: [URLComponents] { state.withLock { $0.requests.filter { $0.path.hasSuffix("tweets") } } }
    func edit(_ edit: @Sendable (inout State) -> Void) { state.withLock { edit(&$0) } }

    var fetch: Fetch {
        { request in
            let parts = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!
            let body: [String: Any] = try self.state.withLock { state in
                state.requests.append(parts)
                func charge(_ what: String, _ price: Int) {
                    if state.charged.insert("\(Int(state.now.timeIntervalSince1970) / 86_400) \(what)").inserted { state.cost += price }
                }
                if parts.path.hasSuffix("ana") {
                    charge("profile", 10)
                    state.profiles += 1
                    if let failure = state.failure { throw failure }
                    return ["data": ["id": "42", "name": "Ana", "username": "ana", "public_metrics": ["followers_count": 100]]]
                }
                let start = parts.value("start_time").map { try! Date($0, strategy: .iso8601) } ?? .distantPast
                let all = state.posts.filter { $0.date >= start && $0.date <= state.now }.sorted { $0.date > $1.date }
                let from = parts.value("pagination_token").map { Int($0)! } ?? 0
                let page = all.dropFirst(from).prefix(Int(parts.value("max_results")!)!)
                for post in page { charge(post.id, 5) }
                if let failure = state.failure { throw failure }
                var meta: [String: Any] = ["result_count": page.count]
                if from + page.count < all.count { meta["next_token"] = "\(from + page.count)" }
                return ["meta": meta, "data": page.map {
                    ["id": $0.id, "text": "Hello", "created_at": $0.date.formatted(.iso8601), "public_metrics": ["impression_count": $0.views]] as [String: Any]
                }]
            }
            return (try JSONSerialization.data(withJSONObject: body), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
    }
}

@Suite final class XMonthTests {
    private let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString)/x.json")
    private let account = XAccount(name: "ana", token: "made-up")!
    private let day: TimeInterval = 86_400
    private let january = try! Date("2027-01-01T00:00:00Z", strategy: .iso8601)

    deinit { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }

    /// A new one every time, like after a restart.
    private func feed(_ x: FakeX) -> XFeed { XFeed(account: account, file: file, fetch: x.fetch) }

    private func read(_ x: FakeX, _ now: Date, _ calendar: Calendar = .utc) async -> Source<XStats> {
        x.edit { $0.now = now }
        return await feed(x).read(now: now, calendar: calendar)
    }

    private func refresh(_ x: FakeX, _ now: Date) async -> Source<XStats> {
        x.edit { $0.now = now }
        return await feed(x).refresh(now: now, calendar: .utc)
    }

    /// One post every so many hours, the first one at the start of January.
    private func posts(_ count: Int, every hours: Double, views: Int = 10) -> [FakeX.Post] {
        (0..<count).map { .init(id: "\($0)", date: january + Double($0) * hours * 3_600, views: views) }
    }

    @Test func addsUpTheMonthOverManyPages() async {
        let x = FakeX(posts(45, every: 6) + [.init(id: "old", date: january - 1, views: 9_000)])
        let now = january + 20 * day
        let month = await read(x, now).value?.month
        #expect(month == .init(start: january, views: 450, posts: 45, updated: now))
        #expect(x.timelines.map { $0.value("max_results") } == ["5", "20", "20", "20"])
        #expect(x.timelines.last?.value("start_time") == "2027-01-01T00:00:00Z")
        #expect(x.timelines.last?.value("exclude") == "retweets,replies")
        #expect(x.cost == 10 + 45 * 5)
    }

    @Test func aSmallMonthNeedsOnlyTheLatestPosts() async {
        let x = FakeX(posts(3, every: 24) + (1...9).map { .init(id: "old \($0)", date: january - Double($0) * day, views: 9_000) })
        #expect(await read(x, january + 10 * day).value?.month?.views == 30)
        #expect(x.timelines.count == 1)
    }

    @Test func theMonthStartsInTheTimeZoneOfTheMac() async throws {
        var ljubljana = Calendar(identifier: .gregorian)
        ljubljana.timeZone = try #require(TimeZone(identifier: "Europe/Ljubljana"))
        // The first one is still from December there, the second one already from January.
        let x = FakeX([.init(id: "1", date: january - 3_601, views: 1), .init(id: "2", date: january - 3_600, views: 20)])
        let month = await read(x, january + 2 * day, ljubljana).value?.month
        #expect(month?.views == 20 && month?.posts == 1 && month?.start == january - 3_600)
    }

    @Test func aDayReadsThreeDaysAndKeepsTheOtherCounts() async {
        let x = FakeX(posts(30, every: 12))
        let first = january + 15 * day
        _ = await read(x, first)
        x.edit { for index in $0.posts.indices { $0.posts[index].views = 1_000 } }
        let before = x.timelines.count
        let next = first + day, stats = await read(x, next).value
        let fresh = stats?.posts.filter { $0.read == next } ?? []
        #expect(fresh.map(\.views) == [1_000, 1_000, 1_000, 1_000, 1_000])
        #expect(stats?.posts.first { $0.id == "0" }?.read == first)
        #expect(stats?.month == .init(start: january, views: 5_250, posts: 30, updated: next))
        #expect(x.timelines.count - before <= 2)
    }

    @Test func everyWeekTheWholeMonthIsReadAgain() async {
        let x = FakeX(posts(20, every: 12))
        let first = january + 10 * day
        _ = await read(x, first)
        x.edit {
            $0.posts.removeAll { $0.id == "3" }
            for index in $0.posts.indices { $0.posts[index].views = 1_000 }
        }
        for later in 1..<7 { #expect(await read(x, first + Double(later) * day).value?.month?.posts == 20) }
        // By then somebody deleted one of them.
        #expect(await read(x, first + 7 * day).value?.month?.views == 19 * 1_000)
    }

    @Test func aMacThatWasOffCatchesUp() async {
        let x = FakeX(posts(60, every: 12))
        _ = await read(x, january + 10 * day)
        #expect(await read(x, january + 16 * day).value?.month?.posts == 33)
    }

    @Test func aNewMonthStartsFromNothing() async throws {
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let x = FakeX(posts(62, every: 12))
        let evening = january + 31 * day + 3_600
        #expect(await read(x, evening, newYork).value?.month?.posts == 61)
        // Midnight there comes hours after the UTC day began, and does not wait for the next one.
        let february = january + 31 * day + 5 * 3_600, profiles = x.state.withLock { $0.profiles }
        let month = await read(x, february, newYork).value?.month
        #expect(month == .init(start: february, views: 0, posts: 0, updated: february))
        #expect(x.state.withLock { $0.profiles } == profiles)
        let asked = x.timelines.count
        _ = await read(x, february + 1_800, newYork)
        #expect(x.timelines.count == asked)
    }

    @Test func lastMonthIsNotShownWhenTheNewOneCannotBeRead() async {
        let x = FakeX(posts(10, every: 24))
        #expect(await read(x, january + 20 * day).value?.month != nil)
        let offline = XFeed(account: account, file: file) { _ in throw FeedError.offline }
        let source = await offline.read(now: january + 32 * day, calendar: .utc)
        #expect(source.value?.followers == 100 && source.value?.month == nil)
        #expect(await read(x, january + 32 * day + 1_800).value?.month?.posts == 0)
    }

    @Test func refreshReadsTheProfileAndFivePosts() async {
        let x = FakeX(posts(30, every: 12))
        _ = await read(x, january + 14 * day)
        x.edit { $0.posts.append(.init(id: "new", date: $0.now + 60, views: 7)); $0.requests = [] }
        let now = january + 14 * day + 3_600
        #expect(await refresh(x, now).value?.month == .init(start: january, views: 297, posts: 30, updated: now))
        #expect(x.state.withLock { $0.requests.count } == 2 && x.timelines.first?.value("max_results") == "5")
    }

    @Test func theFirstRefreshOfADayIsAlsoItsReading() async {
        let x = FakeX(posts(60, every: 4))
        _ = await read(x, january + 5 * day)
        _ = await refresh(x, january + 6 * day)
        #expect(await read(x, january + 6 * day + 3_600).value?.month?.posts == 37)
    }

    @Test func thingsCountOncePerUTCDay() async {
        let x = FakeX(posts(8, every: 1))
        let now = january + 10 * day
        _ = await read(x, now)
        for press in 1...5 { _ = await refresh(x, now + Double(press) * 600) }
        #expect(x.cost == 10 + 8 * 5)
        #expect(await feed(x).spending(now: now) == XSpending(dollars: 0.05, startsOver: january + 31 * day))
        _ = await refresh(x, now + day)
        #expect(await feed(x).spending(now: now + day).dollars == Double(x.cost) / 1_000)
        #expect(await feed(x).spending(now: january + 31 * day).dollars == 0)
    }

    @Test func neverSpendsMoreThanTheLimit() async {
        let x = FakeX(posts(31 * 24, every: 1, views: 1))
        var last: Source<XStats>?
        for half in 0..<62 {
            let now = january + Double(half) * day / 2 + 60
            last = half % 2 == 0 ? await read(x, now) : await refresh(x, now)
            #expect(x.cost <= 2_000)
            let counted = await feed(x).spending(now: now).dollars
            #expect(Int((counted * 1_000).rounded()) == x.cost)
        }
        #expect(x.cost > 1_900)
        // The profile was still read on every one of the 31 days.
        #expect(last?.value?.days.count == 31)
        #expect(last?.problem == "This month's $2 for X is used up")
        #expect(await feed(x).spending(now: january + 30 * day).isUsedUp)

        let february = await read(x, january + 31 * day + 60)
        #expect(february.problem == nil && february.value?.month?.posts == 0)
    }

    @Test func aHugeMonthStopsBeforeTheLimitAndHasNoTotal() async {
        let x = FakeX(posts(700, every: 0.5))
        let source = await read(x, january + 20 * day)
        #expect((1_801...1_890).contains(x.cost))
        #expect(source.value?.month == nil && source.value?.followers == 100)
        // The few cents that are left go to the latest posts, then only the profile is read.
        _ = await read(x, january + 21 * day)
        let asked = x.timelines.count, last = await read(x, january + 22 * day)
        #expect(last.problem == "This month's $2 for X is used up" && last.updated == january + 22 * day)
        #expect(x.timelines.count == asked && x.state.withLock { $0.profiles } == 3)
    }

    @Test func nothingIsAskedWhenEverythingIsSpent() async throws {
        let x = FakeX(posts(5, every: 1)), now = january + 30 * day
        let budget = XBudget(file: file.deletingLastPathComponent().appending(path: "x-spending.json"))
        for _ in 0..<200 { #expect(budget.take(.profile, now: now)) }
        #expect(!budget.take(.profile, now: now))
        #expect(await read(x, now).problem == "This month's $2 for X is used up")
        x.edit { $0.now = now }
        let feed = feed(x)
        await #expect(throws: XFeed.usedUp) { try await feed.connect(now: now, calendar: .utc) }
        #expect(x.cost == 0 && x.state.withLock { $0.requests.isEmpty })
    }

    @Test func anotherAccountHasTheSameLimit() async {
        let x = FakeX(posts(5, every: 1)), now = january + day
        _ = await read(x, now)
        let other = XFeed(account: XAccount(name: "ben", token: "t")!, file: file) { _ in throw FeedError.offline }
        #expect(await other.spending(now: now).dollars == 0.035)
    }

    @Test func aLostAnswerCountsAndIsNotRepeated() async {
        let x = FakeX(posts(5, every: 1)), now = january + day
        x.edit { $0.failure = .lost }
        #expect(await read(x, now).problem == "The connection was lost")
        _ = await read(x, now + 1_800)
        #expect(x.cost == 10 && x.state.withLock { $0.requests.count } == 1)
        #expect(await feed(x).spending(now: now).dollars == 0.01)
    }

    @Test func aRefusalCostsNothing() async {
        let refused = FakeServer(["/2/users/by/username/ana": { _ in (429, [String: Any]()) }])
        let feed = XFeed(account: account, file: file, fetch: refused.fetch)
        _ = await feed.read(now: january, calendar: .utc)
        #expect(await feed.spending(now: january).dollars == 0)
    }

    @Test func aFileFromAnOlderVersionKeepsItsHistory() async throws {
        let now = january + 10 * day, reference = Int(now.timeIntervalSinceReferenceDate)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("""
        {"account":"ana","id":"42","asked":\(reference),"updated":\(reference),"stats":{"name":"Ana","handle":"ana","followers":90,
        "days":[{"date":\(reference - 86_400),"followers":80},{"date":\(reference),"followers":90}],
        "posts":[{"id":"old","text":"Hi","date":\(reference - 40 * 86_400),"views":5,"likes":1,"reposts":0,"replies":0}]}}
        """.utf8).write(to: file)
        let x = FakeX(posts(3, every: 24))
        // What the older version asked for this month counts too.
        #expect(await feed(x).spending(now: now).dollars == 0.07)
        let stats = await read(x, now + 3_600).value
        #expect(stats?.days.map(\.followers) == [80, 90])
        #expect(stats?.posts.last?.id == "old")
        #expect(stats?.month?.views == 30)
        #expect(x.state.withLock { $0.profiles } == 0)
    }
}
