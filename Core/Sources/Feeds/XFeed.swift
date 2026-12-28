import Core
import CryptoKit
import Foundation

public struct XKeys: Codable, Equatable, Sendable {
    public var consumerKey, consumerSecret, token, tokenSecret: String

    public init(consumerKey: String, consumerSecret: String, token: String, tokenSecret: String) {
        self.consumerKey = consumerKey
        self.consumerSecret = consumerSecret
        self.token = token
        self.tokenSecret = tokenSecret
    }

    public var isComplete: Bool { ![consumerKey, consumerSecret, token, tokenSecret].contains("") }
}

/// Asks the official API for the person's own profile and latest posts. X charges by the day, so it asks once per UTC day and keeps the answers.
public actor XFeed {
    struct Store: Codable {
        var asked: Date?
        var problem: String?
        var updated: Date?
        var stats: XStats?
    }

    private let keys: XKeys
    private let file: URL
    private let fetch: Fetch
    private var store: Store

    public init(keys: XKeys, file: URL, fetch: @escaping Fetch = HTTP.fetch) {
        self.keys = keys
        self.file = file
        self.fetch = fetch
        store = (try? JSONDecoder().decode(Store.self, from: Data(contentsOf: file))) ?? Store()
    }

    /// New keys deserve a try on the same day, unless today's answer is already here.
    public static func allowRetry(file: URL) {
        guard var store = try? JSONDecoder().decode(Store.self, from: Data(contentsOf: file)), store.problem != nil else { return }
        store.asked = nil
        store.problem = nil
        try? JSONEncoder().encode(store).write(to: file, options: .atomic)
    }

    public func read(now: Date = .now) async -> Source<XStats> {
        if store.asked.map({ !Self.utc.isDate($0, inSameDayAs: now) }) ?? true { await ask(now) }
        if let problem = store.problem { return .failing(problem, updated: store.updated, store.stats) }
        guard let stats = store.stats, let updated = store.updated else { return .failing("X has not answered yet", updated: nil, nil) }
        return .connected(updated: updated, stats)
    }

    private func ask(_ now: Date) async {
        let before = store.asked
        // Written down first: a crash must not lead to a second request on the same day.
        store.asked = now
        save()
        do {
            let me = try await get("users/me", ["user.fields": "public_metrics"], now).data
            guard let id = me.id.string, id.allSatisfy(\.isNumber), let followers = me.public_metrics.followers_count.int else { throw FeedError.refused("X sent something unexpected") }
            var stats = store.stats ?? XStats(name: "", handle: "", followers: 0)
            stats.name = me.name.string ?? ""
            stats.handle = me.username.string ?? ""
            stats.followers = followers
            stats.days = (stats.days.filter { !Self.utc.isDate($0.date, inSameDayAs: now) } + [.init(date: now, followers: followers)]).suffix(400)
            store.stats = stats
            store.updated = now
            store.problem = nil
            save()

            let posts = try await get("users/\(id)/tweets", ["max_results": "20", "exclude": "retweets,replies", "tweet.fields": "created_at,public_metrics"], now)
            let new = posts.data.list.compactMap { post -> XStats.Post? in
                guard let id = post.id.string, let date = post.created_at.date else { return nil }
                let counts = post.public_metrics
                return .init(
                    id: id, text: Transcript.oneLine(post.text.string ?? "", 280), date: date, views: counts.impression_count.int ?? 0,
                    likes: counts.like_count.int ?? 0, reposts: counts.retweet_count.int ?? 0, replies: counts.reply_count.int ?? 0
                )
            }
            let kept = stats.posts.filter { old in !new.contains { $0.id == old.id } }
            store.stats?.posts = Array((new + kept).sorted { $0.date > $1.date }.prefix(100))
        } catch FeedError.offline {
            // Nothing reached X, so nothing was charged and it may try again.
            store.asked = before
            store.problem = FeedError.offline.message
        } catch {
            store.problem = (error as? FeedError)?.message ?? "X could not be read"
        }
        save()
    }

    private func save() {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(store).write(to: file, options: .atomic)
    }

    private func get(_ path: String, _ query: [String: String], _ now: Date) async throws -> JSON {
        let address = "https://api.x.com/2/\(path)"
        let fields = query.sorted { $0.key < $1.key }.map { "\(Self.escape($0.key))=\(Self.escape($0.value))" }.joined(separator: "&")
        var request = URLRequest(url: URL(string: "\(address)?\(fields)")!)
        request.setValue(Self.authorization(keys, "GET", address, query, nonce: UUID().uuidString.replacing("-", with: ""), now), forHTTPHeaderField: "Authorization")
        let (data, response) = try await fetch(request)
        switch response.statusCode {
        case 200: return JSON(data: data) ?? JSON(nil)
        case 401: throw FeedError.refused("X does not accept these keys")
        case 402, 403: throw FeedError.refused("X does not allow this with your developer account")
        case 429: throw FeedError.refused("X asked to slow down")
        default: throw FeedError.refused("X answered with an error (\(response.statusCode))")
        }
    }

    /// OAuth 1.0a, which lets the app's owner read their own account without a sign-in page.
    static func authorization(_ keys: XKeys, _ method: String, _ address: String, _ query: [String: String], nonce: String, _ now: Date) -> String {
        var oauth = [
            "oauth_consumer_key": keys.consumerKey, "oauth_nonce": nonce, "oauth_signature_method": "HMAC-SHA1",
            "oauth_timestamp": String(Int(now.timeIntervalSince1970)), "oauth_token": keys.token, "oauth_version": "1.0",
        ]
        let fields = oauth.merging(query) { $1 }.map { (escape($0.key), escape($0.value)) }.sorted { $0 < $1 }.map { "\($0)=\($1)" }.joined(separator: "&")
        let base = [method, address, fields].map(escape).joined(separator: "&")
        let key = SymmetricKey(data: Data("\(escape(keys.consumerSecret))&\(escape(keys.tokenSecret))".utf8))
        oauth["oauth_signature"] = Data(HMAC<Insecure.SHA1>.authenticationCode(for: Data(base.utf8), using: key)).base64EncodedString()
        return "OAuth " + oauth.sorted { $0.key < $1.key }.map { "\($0.key)=\"\(escape($0.value))\"" }.joined(separator: ", ")
    }

    private static func escape(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"))!
    }

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
}
