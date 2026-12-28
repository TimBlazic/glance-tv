import Core
import SwiftUI

enum Screen: Hashable {
    case panels, agents, agent(String), week, earned, vision, x, usage, background, sent
}

struct HomeView: View {
    let snapshot: Snapshot?
    var pairAgain: (() -> Void)?
    var opening: SentLink?
    var opened: (SentLink) -> Void = { _ in }
    @State var path: [Screen] = []
    @State private var lastPanel = "agents"
    @State private var lastQuestion: String?
    @State private var player = MusicPlayer()

    var body: some View {
        TimelineView(.everyMinute) { context in
            let snapshot = snapshot ?? Snapshot(made: context.date)
            Group {
                if let screen = path.last {
                    detail(screen, snapshot, context.date)
                        .id(screen)
                        .onExitCommand { back() }
                } else {
                    Button { path = [.panels] } label: { HorizonView(snapshot: snapshot, now: context.date) }
                        .buttonStyle(StillButtonStyle())
                        .onMoveCommand { _ in path = [.panels] }
                }
            }
            .environment(\.goBack) { back() }
            .animation(.easeOut(duration: 0.25), value: path)
        }
        .onChange(of: opening?.id, initial: true) { if opening != nil { path = [.panels, .sent] } }
    }

    private func back() { if !path.isEmpty { path.removeLast() } }

    @ViewBuilder private func detail(_ screen: Screen, _ snapshot: Snapshot, _ now: Date) -> some View {
        switch screen {
        case .panels:
            PanelsView(snapshot: snapshot, now: now, pairAgain: pairAgain, start: lastPanel) { screen, panel in
                lastPanel = panel
                lastQuestion = nil
                path.append(screen)
            }
        case .agents:
            AgentsView(source: snapshot.agents, now: now, start: lastQuestion) {
                lastQuestion = $0.id
                path.append(.agent($0.id))
            }
        case .agent(let id): AgentView(question: snapshot.agents.value?.questions.first { $0.id == id }, now: now)
        case .week: WeekView(source: snapshot.calendar, now: now)
        case .earned: EarnedView(source: snapshot.earnings, now: now)
        case .vision: VisionView(source: snapshot.vision, now: now)
        case .x: XView(source: snapshot.x, now: now)
        case .usage: UsageView(source: snapshot.usage, now: now)
        case .background: BackgroundView(firstName: snapshot.firstName, own: snapshot.ownBackground, now: now)
        case .sent: SentView(latest: opening, links: snapshot.sent, now: now, player: player, opened: opened)
        }
    }
}

private struct StillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}
