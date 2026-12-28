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

/// Asks the official API for one profile and its latest posts. X charges for what it sends, so it asks once per UTC day and keeps the answers.
public actor XFeed {
    struct Store: Codable {
        var account: String?
        var id: String?
        var asked: Date?
        var problem: String?
        var updated: Date?
        var stats: XStats?
    }

    static let noCredits = FeedError.refused("Your X account has no credits left")

    private let account: XAccount
    private let file: URL
    private let fetch: Fetch
    private var store: Store
    private var isAsking = false
    private var lastAnswer: Date?

    public init(account: XAccount, file: URL, fetch: @escaping Fetch = HTTP.fetch) {
        self.account = account
        self.file = file
        self.fetch = fetch
        let saved = try? JSONDecoder().decode(Store.self, from: Data(contentsOf: file))
        store = saved.flatMap { $0.account == account.name.lowercased() ? $0 : nil } ?? Store(account: account.name.lowercased())
    }

    /// The one check when the person connects. Nothing is kept unless X answers.
    public func connect(now: Date = .now) async throws -> Source<XStats> {
        try await ask(now)
        store.asked = now
        store.problem = nil
        lastAnswer = now
        save()
        return await read(now: now)
    }

    public func read(now: Date = .now) async -> Source<XStats> {
        if store.asked.map({ !Self.utc.isDate($0, inSameDayAs: now) }) ?? true { await askOnce(now) }
        if let problem = store.problem { return .failing(problem, updated: store.updated, store.stats) }
        guard let stats = store.stats, let updated = store.updated else { return .failing("X has not answered yet", updated: nil, nil) }
        return .connected(updated: updated, stats)
    }

    /// When the person asks. X charges the same profile and post only once per UTC day, so this costs next to nothing.
    public func refresh(now: Date = .now) async -> Source<XStats> {
        if !isAsking, lastAnswer.map({ now.timeIntervalSince($0) >= 60 }) ?? true { await askOnce(now, everything: true) }
        return await read(now: now)
    }

    private func askOnce(_ now: Date, everything: Bool = false) async {
        guard !isAsking else { return }
        isAsking = true
        defer { isAsking = false }
        let before = store.asked
        // Written down first: a crash must not lead to a second request on the same day.
        store.asked = now
        save()
        do {
            try await ask(now, everything: everything)
            store.problem = nil
            lastAnswer = now
        } catch let error as FeedError {
            // X sent nothing, so nothing was charged and it may try again.
            if [.offline, Self.noCredits].contains(error) { store.asked = before } else { lastAnswer = now }
            store.problem = error.message
        } catch {
            store.problem = "X could not be read"
        }
        save()
    }

    private func ask(_ now: Date, everything: Bool = false) async throws {
        // A second try on the same day needs only the posts.
        if everything || store.id == nil || !(store.updated.map { Self.utc.isDate($0, inSameDayAs: now) } ?? false) {
            let found = try await get("users/by/username/\(account.name)", ["user.fields": "public_metrics"])
            guard found.data.exists else { throw FeedError.refused("X does not know @\(account.name)") }
            guard let id = found.data.id.string, id.allSatisfy(\.isNumber), let followers = found.data.public_metrics.followers_count.int else { throw FeedError.refused("X sent something unexpected") }
            var stats = store.stats ?? XStats(name: "", handle: "", followers: 0)
            stats.name = found.data.name.string ?? ""
            stats.handle = found.data.username.string ?? account.name
            stats.followers = followers
            stats.days = (stats.days.filter { !Self.utc.isDate($0.date, inSameDayAs: now) } + [.init(date: now, followers: followers)]).suffix(400)
            store.id = id
            store.stats = stats
            store.updated = now
        }
        guard let id = store.id else { return }
        // Five is the fewest X allows.
        let posts = try await get("users/\(id)/tweets", ["max_results": "5", "exclude": "retweets,replies", "tweet.fields": "created_at,public_metrics"])
        let new = posts.data.list.compactMap { post -> XStats.Post? in
            guard let id = post.id.string, let date = post.created_at.date else { return nil }
            let counts = post.public_metrics
            return .init(
                id: id, text: Transcript.oneLine(post.text.string ?? "", 280), date: date, views: counts.impression_count.int ?? 0,
                likes: counts.like_count.int ?? 0, reposts: counts.retweet_count.int ?? 0, replies: counts.reply_count.int ?? 0, read: now
            )
        }
        let kept = (store.stats?.posts ?? []).filter { old in !new.contains { $0.id == old.id } }
        store.stats?.posts = Array((new + kept).sorted { $0.date > $1.date }.prefix(100))
    }

    private func save() {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(store).write(to: file, options: .atomic)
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

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
}
