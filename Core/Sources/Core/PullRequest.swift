import Foundation

/// A pull request that waits for the person.
public struct PullRequest: Codable, Equatable, Identifiable, Sendable {
    public enum Reason: String, Codable, Sendable { case review, assigned, changes, conflicts, checks, ready }

    public var id: String
    public var title: String
    public var project: String
    public var number: Int
    /// Nil for the person's own.
    public var author: String?
    public var reason: Reason
    public var updated: Date

    public init(id: String, title: String, project: String, number: Int, author: String? = nil, reason: Reason, updated: Date) {
        self.id = id
        self.title = title
        self.project = project
        self.number = number
        self.author = author
        self.reason = reason
        self.updated = updated
    }
}
