import Core
import SwiftUI

enum Screen: Hashable {
    case agents, agent(String), week, earned, vision, x, usage, pulls, background, sent
}

struct HomeView: View {
    let snapshot: Snapshot?
    var pairAgain: (() -> Void)?
    var opening: SentLink?
    var opened: (SentLink) -> Void = { _ in }
    @State var path: [Screen] = []
    @State private var lastItem = "agents"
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
                    HorizonView(snapshot: snapshot, now: context.date, pairAgain: pairAgain, start: lastItem) { screen, item in
                        lastItem = item
                        lastQuestion = nil
                        path = [screen]
                    }
                }
            }
            .environment(\.goBack) { back() }
            .environment(\.temperature, snapshot.weather?.text(now: context.date))
            .animation(.easeOut(duration: 0.25), value: path)
        }
        .onChange(of: opening?.id, initial: true) { if opening != nil { (path, lastItem) = ([.sent], "sent") } }
        .onChange(of: snapshot?.home) { _, home in
            // A screen closes when nothing on Home leads to it any more.
            guard let open = path.first, HomePart.allCases.contains(where: { $0.screen == open }) else { return }
            // Not in the same update in which it loses its content, or focus goes to the first button on Home.
            if !(home ?? .standard).shown.contains(where: { $0.screen == open }) { Task { path = [] } }
        }
    }

    private func back() { if !path.isEmpty { path.removeLast() } }

    @ViewBuilder private func detail(_ screen: Screen, _ snapshot: Snapshot, _ now: Date) -> some View {
        switch screen {
        case .agents:
            AgentsView(source: snapshot.agents, now: now, start: lastQuestion) {
                lastQuestion = $0.id
                path.append(.agent($0.id))
            }
        case .agent(let id): AgentView(question: snapshot.agents.value?.questions.first { $0.id == id }, now: now)
        case .week: WeekView(source: snapshot.calendar, calendars: snapshot.calendars ?? [], now: now)
        case .earned: EarnedView(source: snapshot.earnings, now: now)
        case .vision: VisionView(source: snapshot.vision, now: now)
        case .x: XView(source: snapshot.x, now: now)
        case .usage: UsageView(source: snapshot.usage, now: now)
        case .pulls: PullsView(source: snapshot.pulls ?? .notConnected, now: now)
        case .background: BackgroundView(firstName: snapshot.firstName, own: snapshot.ownBackground, now: now)
        case .sent: SentView(latest: opening, links: snapshot.sent, now: now, player: player, opened: opened)
        }
    }
}
