import Core
import SwiftUI

struct HomeView: View {
    let snapshot: Snapshot?
    let status: String?
    var pairAgain: (() -> Void)?
    @State private var showsPanels = false

    var body: some View {
        TimelineView(.everyMinute) { context in
            let snapshot = snapshot ?? Snapshot(made: context.date)
            if showsPanels {
                PanelsView(snapshot: snapshot, status: status, now: context.date, pairAgain: pairAgain)
                    .onExitCommand { showsPanels = false }
            } else {
                Button { showsPanels = true } label: {
                    HorizonView(snapshot: snapshot, status: status, now: context.date)
                }
                .buttonStyle(StillButtonStyle())
                .onMoveCommand { _ in showsPanels = true }
            }
        }
    }
}

private struct StillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}
