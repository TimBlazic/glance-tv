import Core
import Foundation
import Testing
@testable import Feeds

@Suite struct GitHubFeedTests {
    private func node(_ id: String, _ more: String = "") -> String {
        #"{"id":"\#(id)","title":"Title \#(id)","number":7,"updatedAt":"2027-01-0\#(id)T10:00:00Z","author":{"login":"ana"},"repository":{"name":"shop"}\#(more)}"#
    }

    private func own(_ id: String, review: String = "null", mergeable: String = "MERGEABLE", checks: String? = nil, isDraft: Bool = false) -> String {
        let state = checks.map { #"{"state":"\#($0)"}"# } ?? "null"
        return node(id, #","isDraft":\#(isDraft),"reviewDecision":\#(review),"mergeable":"\#(mergeable)","commits":{"nodes":[{"commit":{"statusCheckRollup":\#(state)}}]}"#)
    }

    private func feed(review: [String] = [], assigned: [String] = [], own: [String] = [], status: Int32 = 0) -> GitHubFeed {
        func list(_ nodes: [String]) -> String { #"{"nodes":[\#(nodes.joined(separator: ","))]}"# }
        let answer = Data(#"{"data":{"review":\#(list(review)),"assigned":\#(list(assigned)),"own":\#(list(own))}}"#.utf8)
        return GitHubFeed { _ in (status, answer) }
    }

    @Test func listsEachOnceWithTheNewestFirst() async throws {
        let pulls = try await feed(review: [node("1"), node("3")], assigned: [node("3"), node("2")]).read()
        #expect(pulls.map(\.id) == ["3", "2", "1"] && pulls.map(\.reason) == [.review, .assigned, .review])
        #expect(pulls[0].author == "ana" && pulls[0].project == "shop" && pulls[0].number == 7)
    }

    @Test func ownOnesCountOnlyWhenThePersonIsNext() async throws {
        let pulls = try await feed(own: [
            own("1"), own("2", review: #""CHANGES_REQUESTED""#), own("3", mergeable: "CONFLICTING"), own("4", checks: "FAILURE"), own("5", review: #""APPROVED""#, checks: "SUCCESS"),
            own("6", checks: "PENDING"), own("7", review: #""REVIEW_REQUIRED""#), own("8", isDraft: true),
        ]).read()
        #expect(pulls.map(\.id) == ["5", "4", "3", "2", "1"])
        #expect(pulls.map(\.reason) == [.ready, .checks, .conflicts, .changes, .ready])
        #expect(pulls.allSatisfy { $0.author == nil })
    }

    @Test func saysWhatIsWrong() async {
        let signedOut = FeedError.refused("Run gh auth login in Terminal")
        await #expect(throws: signedOut) { try await feed(status: 4).read() }
        await #expect(throws: signedOut) { try await GitHubFeed { _ in (1, Data(#"{"message":"Bad credentials"}"#.utf8)) }.read() }
        await #expect(throws: FeedError.refused("GitHub did not answer")) { try await GitHubFeed { _ in (1, Data()) }.read() }
        await #expect(throws: FeedError.refused("The GitHub CLI was not found on your Mac")) { try await GitHubFeed(run: nil).read() }
    }
}
