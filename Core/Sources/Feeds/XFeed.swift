import Core
import Foundation

public struct XAccount: Codable, Equatable, Sendable {
    public let name: String
    public let token: String

    /// Nil when it cannot be the name of an account.
    public init?(name: String, token: String) {
        var name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.hasPrefix("@") { name.removeFirst() }
        guard name.wholeMatch(of: /[A-Za-z0-9_]{1,20}/) != nil else { return nil }
        self.name = name
        self.token = token.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Asks the official API for one profile and its latest posts. X charges for what it sends, so it asks once per UTC day, keeps the answers and stops at a monthly limit.
public actor XFeed {
    /// The posts published in one month of this Mac's calendar.
    struct Month: Codable {
        struct Count: Codable {
            var views: Int
            var read: Date
        }

        var start: Date
        var posts: [String: Count] = [:]
        /// Every post published before this is known.
        var seen: Date?
        /// When the whole month was read last.
        var full: Date?
    }

    struct Store: Codable {
        var account: String?
        var id: String?
        var asked: Date?
        var problem: String?
        var updated: Date?
        var stats: XStats?
        var month: Month?
        /// The month that was asked for, also when X did not answer.
        var monthAsked: Date?
    }

    static let usedUp = FeedError.refused("This month's $\(XSpending.limit) for X is used up")
    static let noCredits = FeedError.refused("Your X account has no credits left")

    private let account: XAccount
    private let file: URL
    private let fetch: Fetch
    private let budget: XBudget
    private var store: Store
    private var isAsking = false
    private var lastAnswer: Date?

    public init(account: XAccount, file: URL, fetch: @escaping Fetch = HTTP.fetch) {
        self.account = account
        self.file = file
        self.fetch = fetch
        let saved = try? JSONDecoder().decode(Store.self, from: Data(contentsOf: file))
        budget = XBudget(file: file.deletingLastPathComponent().appending(path: "x-spending.json"), earlierDays: saved?.stats?.days.map(\.date) ?? [])
        store = saved.flatMap { $0.account == account.name.lowercased() ? $0 : nil } ?? Store(account: account.name.lowercased())
    }

    public func spending(now: Date = .now) -> XSpending { budget.spending(now: now) }

    /// The one check when the person connects. Nothing is kept unless X answers.
    public func connect(now: Date = .now, calendar: Calendar = .current) async throws -> Source<XStats> {
        let month = calendar.dateInterval(of: .month, for: now)!.start
        try await ask(now, month, everything: true)
        guard store.updated == now else { throw Self.usedUp }
        store.asked = now
        store.monthAsked = month
        store.problem = nil
        lastAnswer = now
        save()
        return await read(now: now, calendar: calendar)
    }

    public func read(now: Date = .now, calendar: Calendar = .current) async -> Source<XStats> {
        let month = calendar.dateInterval(of: .month, for: now)!.start
        if isDue(now, month) { await askOnce(now, month) }
        var stats = store.stats
        if let known = store.month, known.start == month, known.full != nil, let seen = known.seen {
            stats?.month = .init(start: month, views: known.posts.values.reduce(0) { $0 + $1.views }, posts: known.posts.count, updated: seen)
        }
        if let problem = store.problem { return .failing(problem, updated: store.updated, stats) }
        if budget.spending(now: now).isUsedUp { return .failing(Self.usedUp.message, updated: store.updated, stats) }
        guard let stats, let updated = store.updated else { return .failing("X has not answered yet", updated: nil, nil) }
        return .connected(updated: updated, stats)
    }

    /// When the person asks. X charges the same profile and post only once per UTC day, so this costs next to nothing.
    public func refresh(now: Date = .now, calendar: Calendar = .current) async -> Source<XStats> {
        let month = calendar.dateInterval(of: .month, for: now)!.start
        if !isAsking, lastAnswer.map({ now.timeIntervalSince($0) >= 60 }) ?? true {
            await askOnce(now, month, everything: true, onlyLatest: !isDue(now, month))
        }
        return await read(now: now, calendar: calendar)
    }

    /// Once per UTC day, and when a new month begins here in the middle of one.
    private func isDue(_ now: Date, _ month: Date) -> Bool {
        store.asked.map { !Calendar.utc.isDate($0, inSameDayAs: now) } ?? true || (store.month?.start != month && store.monthAsked != month)
    }

    private func askOnce(_ now: Date, _ month: Date, everything: Bool = false, onlyLatest: Bool = false) async {
        guard !isAsking else { return }
        isAsking = true
        defer { isAsking = false }
        let before = (store.asked, store.monthAsked)
        // Written down first: a crash must not lead to a second request on the same day.
        store.asked = now
        store.monthAsked = month
        save()
        do {
            try await ask(now, month, everything: everything, onlyLatest: onlyLatest)
            store.problem = nil
            lastAnswer = now
        } catch let error as FeedError {
            // X sent nothing, so nothing was charged and it may try again.
            if [.offline, Self.noCredits].contains(error) { (store.asked, store.monthAsked) = before } else { lastAnswer = now }
            store.problem = error.message
        } catch {
            store.problem = "X could not be read"
        }
        save()
    }

    /// Leaves out what the budget does not allow.
    private func ask(_ now: Date, _ month: Date, everything: Bool = false, onlyLatest: Bool = false) async throws {
        // A second try on the same day needs only the posts.
        if everything || store.id == nil || !(store.updated.map { Calendar.utc.isDate($0, inSameDayAs: now) } ?? false), budget.take(.profile, now: now) {
            let found = try await get("users/by/username/\(account.name)", ["user.fields": "public_metrics"], .profile, now)
            budget.settleProfile(now: now)
            guard found.data.exists else { throw FeedError.refused("X does not know @\(account.name)") }
            guard let id = found.data.id.string, id.allSatisfy(\.isNumber), let followers = found.data.public_metrics.followers_count.int else { throw FeedError.refused("X sent something unexpected") }
            var stats = store.stats ?? XStats(name: "", handle: "", followers: 0)
            stats.name = found.data.name.string ?? ""
            stats.handle = found.data.username.string ?? account.name
            stats.followers = followers
            stats.days = (stats.days.filter { !Calendar.utc.isDate($0.date, inSameDayAs: now) } + [.init(date: now, followers: followers)]).suffix(400)
            store.id = id
            store.stats = stats
            store.updated = now
        }
        if let id = store.id { try await askPosts(id, now, month, onlyLatest: onlyLatest) }
    }

    /// The latest five, then everything since three days ago, or since the start of the month once a week.
    private func askPosts(_ id: String, _ now: Date, _ start: Date, onlyLatest: Bool) async throws {
        var month = store.month.flatMap { $0.start == start ? $0 : nil } ?? Month(start: start)
        store.month = month
        let isFull = !onlyLatest && (month.full.map {
            Calendar.utc.dateComponents([.day], from: Calendar.utc.startOfDay(for: $0), to: now).day! >= 7 && budget.canReread(month.posts.count, now: now)
        } ?? true)
        // A Mac that was off for longer than three days catches up.
        let known = month.seen ?? start
        let since = onlyLatest ? known : min(now - 3 * 86_400, isFull ? start : known)

        // Five is the fewest X allows.
        guard let latest = try await page(id, 5, now: now) else { return }
        var ids = latest.ids, isComplete = latest.next == nil || latest.oldest.map { $0 < since } ?? false
        if !isComplete, !onlyLatest {
            let size = budget.canTake(.posts(20), now: now) ? 20 : 5
            var next: String?, asked: Set<String> = []
            repeat {
                guard let page = try await page(id, size, since: since, next: next, now: now) else { return }
                ids.formUnion(page.ids)
                next = page.next
            } while next.map { asked.insert($0).inserted } ?? false
            isComplete = next == nil
        }
        guard isComplete, let found = store.month else { return }
        month = found
        month.seen = now
        if isFull {
            month.full = now
            // What is missing now was deleted.
            month.posts = month.posts.filter { ids.contains($0.key) }
        }
        store.month = month
    }

    /// Nil when it could pass the monthly limit.
    private func page(_ id: String, _ size: Int, since: Date? = nil, next: String? = nil, now: Date) async throws -> (ids: Set<String>, oldest: Date?, next: String?)? {
        guard budget.take(.posts(size), now: now) else { return nil }
        var query = ["max_results": "\(size)", "exclude": "retweets,replies", "tweet.fields": "created_at,public_metrics"]
        query["start_time"] = since?.formatted(.iso8601)
        query["pagination_token"] = next
        let answer = try await get("users/\(id)/tweets", query, .posts(size), now)
        guard answer.data.array != nil || answer.meta.exists else { throw FeedError.refused("X sent something unexpected") }
        budget.settlePosts(answer.data.list.map { $0.id.string ?? UUID().uuidString }, of: size, now: now)
        let new = answer.data.list.compactMap { post -> XStats.Post? in
            guard let id = post.id.string, let date = post.created_at.date else { return nil }
            let counts = post.public_metrics
            return .init(
                id: id, text: Transcript.oneLine(post.text.string ?? "", 280), date: date, views: counts.impression_count.int ?? 0,
                likes: counts.like_count.int ?? 0, reposts: counts.retweet_count.int ?? 0, replies: counts.reply_count.int ?? 0, read: now
            )
        }
        let ids = Set(new.map(\.id))
        let kept = (store.stats?.posts ?? []).filter { !ids.contains($0.id) }
        store.stats?.posts = Array((new + kept).sorted { $0.date > $1.date }.prefix(100))
        if let start = store.month?.start {
            for post in new where post.date >= start { store.month?.posts[post.id] = .init(views: post.views, read: now) }
        }
        return (ids, new.map(\.date).min(), answer.meta.next_token.string)
    }

    private func save() {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(store).write(to: file, options: .atomic)
    }

    /// Gives the money back when X certainly charged nothing. An answer that got lost stays paid.
    private func get(_ path: String, _ query: [String: String], _ read: XBudget.Read, _ now: Date) async throws -> JSON {
        do {
            return try await get(path, query)
        } catch let error as FeedError where error != .lost {
            budget.giveBack(read, now: now)
            throw error
        }
    }

    private func get(_ path: String, _ query: [String: String]) async throws -> JSON {
        var url = URLComponents(string: "https://api.x.com/2/\(path)")!
        url.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        var request = URLRequest(url: url.url!)
        request.setValue("Bearer \(account.token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await fetch(request)
        switch response.statusCode {
        case 200: return JSON(data: data) ?? JSON(nil)
        case 401: throw FeedError.refused("X does not accept this Bearer Token")
        case 402: throw Self.noCredits
        case 403: throw FeedError.refused("X does not let this app read posts")
        case 404: throw FeedError.refused("X does not know @\(account.name)")
        case 429: throw FeedError.refused("X asked to slow down")
        default: throw FeedError.refused("X answered with an error (\(response.statusCode))")
        }
    }
}
