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
        guard let data = try? JSONEncoder().encode(snapshot), data.count <= Self.limit else { return false }
        defaults.set(data, forKey: Self.key)
        return true
    }

    public func clear() { defaults.removeObject(forKey: Self.key) }
}
