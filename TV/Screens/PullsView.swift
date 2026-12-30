import Core
import SwiftUI

struct PullsView: View {
    let source: Source<[PullRequest]>
    let now: Date
    private static let most = 6

    var body: some View {
        let pulls = source.value ?? []
        ZStack(alignment: .topLeading) {
            PhotoHeader(landscape: .victory, top: 60, height: 482)
            PixelText("PULL REQUESTS", size: 130, glows: true).placed(x: 292, y: 64)
            Clock(now: now, note: source.note(now: now))
            if pulls.isEmpty {
                Message(title: source.value == nil ? source.problem ?? "Not connected" : "Nothing waits for you", detail: "You will see it here when a pull request on GitHub needs you.").placed(x: 80, y: 276)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Waiting for you").padding(.bottom, 10)
                    ForEach(pulls.prefix(Self.most)) { row($0) }
                    if pulls.count > Self.most { Text("And \(pulls.count - Self.most) more on GitHub").opacity(0.64).padding(.top, 24) }
                }
                .placed(x: 80, y: 250, width: 1760)
            }
            BackButton().placed(x: 80, y: 78)
        }
        .screen()
    }

    private func row(_ pull: PullRequest) -> some View {
        HStack(spacing: 40) {
            VStack(alignment: .leading, spacing: 4) {
                Text(pull.title).font(.text(36, .medium))
                Text("\(pull.project) #\(String(pull.number))\(pull.author.map { ", from \($0)" } ?? "")").opacity(0.64)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(pull.reason.text).font(.text(27, .medium)).frame(height: 44)
                Text(pull.updated.ago(now: now)).opacity(0.64)
            }
            .fixedSize()
        }
        .lineLimit(1)
        .padding(.vertical, 16)
        .overlay(alignment: .bottom) { Color.paper.opacity(0.15).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }
}

private extension PullRequest.Reason {
    var text: String {
        switch self {
        case .review: "Needs your review"
        case .assigned: "Assigned to you"
        case .changes: "Changes requested"
        case .conflicts: "Has conflicts"
        case .checks: "Checks failed"
        case .ready: "Ready to merge"
        }
    }
}
