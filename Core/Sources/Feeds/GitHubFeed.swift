import Core
import Foundation

/// Asks the GitHub CLI, which uses its own sign-in, for open pull requests that wait for the person.
public struct GitHubFeed: Sendable {
    public typealias Run = @Sendable (_ arguments: [String]) async -> (status: Int32, output: Data)?

    private let run: Run?

    public init() {
        if let path = Command.find(["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "\(URL.homeDirectory.path)/.local/bin/gh"]) {
            run = { await Command.run(path, $0, environment: ["GH_PROMPT_DISABLED": "1", "GH_NO_UPDATE_NOTIFIER": "1"]) }
        } else {
            run = nil
        }
    }

    init(run: Run?) { self.run = run }

    public var isAvailable: Bool { run != nil }

    public func read() async throws -> [PullRequest] {
        guard let run else { throw FeedError.refused("The GitHub CLI was not found on your Mac") }
        guard let (status, output) = await run(["api", "graphql", "-f", "query=\(Self.query)"]) else { throw FeedError.refused("The GitHub CLI did not start") }
        // gh ends with 4 when nobody is signed in.
        guard status != 4 else { throw FeedError.refused("Run gh auth login in Terminal") }
        let answer = JSON(data: output)
        guard let data = answer?.data, data.own.nodes.exists else {
            throw FeedError.refused(answer?.message.string == "Bad credentials" ? "Run gh auth login in Terminal" : "GitHub did not answer")
        }
        let all = data.review.nodes.list.compactMap { Self.pull($0, .review) } + data.assigned.nodes.list.compactMap { Self.pull($0, .assigned) }
            + data.own.nodes.list.compactMap { node in Self.reason(node).flatMap { Self.pull(node, $0) } }
        var seen: Set<String> = []
        return all.filter { seen.insert($0.id).inserted }.sorted { $0.updated > $1.updated }
    }

    /// Nil while the next step is up to a reviewer or to the checks.
    private static func reason(_ node: JSON) -> PullRequest.Reason? {
        let review = node.reviewDecision.string, checks = node.commits.nodes.list.first?.commit.statusCheckRollup.state.string
        if node.isDraft.bool { return nil }
        if review == "CHANGES_REQUESTED" { return .changes }
        if node.mergeable.string == "CONFLICTING" { return .conflicts }
        if checks == "FAILURE" || checks == "ERROR" { return .checks }
        return review == "REVIEW_REQUIRED" || checks == "PENDING" || checks == "EXPECTED" ? nil : .ready
    }

    private static func pull(_ node: JSON, _ reason: PullRequest.Reason) -> PullRequest? {
        guard let id = node.id.string, let title = node.title.string, let project = node.repository.name.string, let number = node["number"].int, let updated = node.updatedAt.date else { return nil }
        let isOther = reason == .review || reason == .assigned
        return PullRequest(id: id, title: title, project: project, number: number, author: isOther ? node.author.login.string : nil, reason: reason, updated: updated)
    }

    private static let query = """
    query {
      review: search(type: ISSUE, first: 50, query: "is:pr is:open draft:false archived:false review-requested:@me") { nodes { ...pull } }
      assigned: search(type: ISSUE, first: 50, query: "is:pr is:open draft:false archived:false assignee:@me -author:@me") { nodes { ...pull } }
      own: search(type: ISSUE, first: 50, query: "is:pr is:open draft:false archived:false author:@me") {
        nodes { ...pull ... on PullRequest { isDraft reviewDecision mergeable commits(last: 1) { nodes { commit { statusCheckRollup { state } } } } } }
      }
    }
    fragment pull on PullRequest { id title number updatedAt author { login } repository { name } }
    """
}
