import Foundation

/// tvOS only keeps UserDefaults for good, and ends an app that puts more than 1 MB there.
public struct SnapshotCache: @unchecked Sendable {
    public static let limit = 300_000
    private static let key = "snapshot"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func load() -> Snapshot? {
        defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Snapshot.self, from: $0) }
    }

    @discardableResult
    public func save(_ snapshot: Snapshot) -> Bool {
        guard var data = try? JSONEncoder().encode(snapshot) else { return false }
        if data.count > Self.limit, let events = snapshot.calendar.value {
            // Only this week is needed until the Mac is back.
            var small = snapshot
            let week = events.thisWeek(now: snapshot.made).map { event in
                var event = event
                event.notes = nil
                return event
            }
            small.calendar = snapshot.calendar.problem.map { .failing($0, updated: snapshot.calendar.updated, week) } ?? .connected(updated: snapshot.calendar.updated ?? snapshot.made, week)
            data = (try? JSONEncoder().encode(small)) ?? data
        }
        guard data.count <= Self.limit else { return false }
        defaults.set(data, forKey: Self.key)
        return true
    }

    public func clear() { defaults.removeObject(forKey: Self.key) }
}
