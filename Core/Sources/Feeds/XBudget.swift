import Foundation
import Synchronization

/// What this app has spent at X since the first of the month.
public struct XSpending: Equatable, Sendable {
    public static let limit = 2
    public let dollars: Double
    /// No more posts this month. The profile is still read once a day.
    public let isUsedUp: Bool
    public let startsOver: Date

    public init(dollars: Double, isUsedUp: Bool = false, startsOver: Date) {
        self.dollars = dollars
        self.isUsedUp = isUsedUp
        self.startsOver = startsOver
    }
}

/// Keeps the app under its monthly limit. Every read is written down at its highest price before X is asked, and corrected when the answer is there.
/// It has a file of its own, so another account or a new token does not start it over.
struct XBudget: Sendable {
    enum Read { case profile, posts(Int) }

    /// In tenths of a cent.
    static let limit = XSpending.limit * 1_000, profile = 10, post = 5

    private struct Saved: Codable {
        var month: Date
        var spent = 0
        var day: Date
        var hasProfile = false
        var posts: Set<String> = []
    }

    let file: URL
    /// The days that a version without this file asked on.
    var earlierDays: [Date] = []
    private static let lock = Mutex(())

    /// False when it could pass the limit. Then X must not be asked.
    func take(_ read: Read, now: Date) -> Bool {
        change(now) {
            guard fits(read, $0, now) else { return false }
            $0.spent += Self.price(read)
            return true
        }
    }

    func giveBack(_ read: Read, now: Date) {
        _ = change(now) {
            $0.spent -= Self.price(read)
            return true
        }
    }

    /// X charges the same profile or post once per UTC day.
    func settleProfile(now: Date) {
        _ = change(now) {
            if $0.hasProfile { $0.spent -= Self.profile }
            $0.hasProfile = true
            return true
        }
    }

    func settlePosts(_ ids: [String], of count: Int, now: Date) {
        _ = change(now) {
            let new = Set(ids).subtracting($0.posts)
            $0.spent -= (count - new.count) * Self.post
            $0.posts.formUnion(new)
            return true
        }
    }

    func canTake(_ read: Read, now: Date) -> Bool { Self.lock.withLock { _ in fits(read, load(now), now) } }

    /// Whether the whole month can be read again and the latest posts still every day after that.
    func canReread(_ count: Int, now: Date) -> Bool {
        canTake(.posts(count + 5 + 5 * Self.daysLeft(now)), now: now)
    }

    func spending(now: Date) -> XSpending {
        let saved = Self.lock.withLock { _ in load(now) }
        return XSpending(
            dollars: Double(saved.spent) / 1_000, isUsedUp: !fits(.posts(5), saved, now),
            startsOver: Calendar.utc.dateInterval(of: .month, for: now)!.end
        )
    }

    /// Posts leave enough for the profile on every day that is left.
    private func fits(_ read: Read, _ saved: Saved, _ now: Date) -> Bool {
        let kept = switch read {
        case .profile: 0
        case .posts: (Self.daysLeft(now) + (saved.hasProfile ? 0 : 1)) * Self.profile
        }
        return saved.spent + Self.price(read) + kept <= Self.limit
    }

    private static func price(_ read: Read) -> Int {
        switch read {
        case .profile: profile
        case .posts(let count): count * post
        }
    }

    private static func daysLeft(_ now: Date) -> Int {
        Calendar.utc.range(of: .day, in: .month, for: now)!.count - Calendar.utc.component(.day, from: now)
    }

    /// False when it could not be saved, because then nobody would know about the read.
    private func change(_ now: Date, _ edit: (inout Saved) -> Bool) -> Bool {
        Self.lock.withLock { _ in
            var saved = load(now)
            guard edit(&saved) else { return false }
            saved.spent = max(0, saved.spent)
            do {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(saved).write(to: file, options: .atomic)
                return true
            } catch {
                return false
            }
        }
    }

    private func load(_ now: Date) -> Saved {
        let month = Calendar.utc.dateInterval(of: .month, for: now)!.start, day = Calendar.utc.startOfDay(for: now)
        guard let data = try? Data(contentsOf: file) else {
            let days = earlierDays.filter { $0 >= month && $0 <= now }
            return Saved(month: month, spent: days.count * (Self.profile + 5 * Self.post), day: day, hasProfile: days.contains { $0 >= day })
        }
        guard var saved = try? JSONDecoder().decode(Saved.self, from: data) else {
            // Nobody knows what was spent, so nothing more is until the next month.
            let full = Saved(month: month, spent: Self.limit, day: day)
            try? JSONEncoder().encode(full).write(to: file, options: .atomic)
            return full
        }
        guard saved.month == month else { return Saved(month: month, day: day) }
        if saved.day != day {
            saved.day = day
            saved.hasProfile = false
            saved.posts = []
        }
        return saved
    }
}

extension Calendar {
    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
}
