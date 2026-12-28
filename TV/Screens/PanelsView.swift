import Core
import SwiftUI

struct PanelsView: View {
    let snapshot: Snapshot
    let now: Date
    var pairAgain: (() -> Void)?
    let start: String
    let open: (Screen, String) -> Void
    @State private var asksToPair = false
    @FocusState private var focused: String?
    @AppStorage(Background.key) private var background = Background.standard
    @Environment(\.status) private var status
    @Environment(\.pictureURL) private var pictureURL

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 20) {
                hero.zIndex(0)
                card("agents", .agents) { agents }
            }
            HStack(spacing: 20) {
                HStack(spacing: 0) {
                    card("earned", .earned, corners: .init(topLeading: 16, bottomLeading: 16)) { earned }
                    card("x", .x, corners: .init(bottomTrailing: 16, topTrailing: 16)) { followers }
                }
                .zIndex(["earned", "x"].contains(focused) ? 1 : 0)
                card("week", .week) { week }
                card("usage", .usage) { usage }
                card("vision", .vision) {
                    VisionBoard(source: snapshot.vision, size: CGSize(width: 158, height: 188), gap: 4, radius: 0)
                }
            }
        }
        .padding(EdgeInsets(top: 60, leading: 80, bottom: 60, trailing: 80))
        .screen()
        .defaultFocus($focused, start, priority: .userInitiated)
        .task { focused = start }
        .confirmationDialog("Pair with a Mac again?", isPresented: $asksToPair) {
            Button("Show a new code", role: .destructive) { pairAgain?() }
        } message: {
            Text("This Apple TV forgets the Mac it is paired with and everything that Mac sent.")
        }
    }

    private func card(_ id: String, _ screen: Screen, corners: RectangleCornerRadii = .all(16), @ViewBuilder content: () -> some View) -> some View {
        Button { open(screen, id) } label: { content() }
            .buttonStyle(CardButtonStyle(corners: corners))
            .focused($focused, equals: id)
            .zIndex(focused == id ? 1 : 0)
    }

    private var photo: URL? {
        switch background {
        case .standard: Landscape.alps.url
        case .landscape(let landscape): landscape.url
        case .own: snapshot.ownBackground.flatMap(pictureURL.url) ?? Landscape.alps.url
        }
    }

    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            Backdrop(url: photo).frame(width: 1090, height: 560)
            LinearGradient(colors: [.ink.opacity(0), .ink.opacity(0.85)], startPoint: UnitPoint(x: 0, y: 0.36), endPoint: .bottom)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(now.fullDay)
                    if let status { Text(status).opacity(0.64) }
                }
                Spacer()
                Text(now.clock)
            }
            .padding(EdgeInsets(top: 34, leading: 38, bottom: 0, trailing: 38))
            .frame(maxHeight: .infinity, alignment: .top)
            welcome.padding(EdgeInsets(top: 0, leading: 38, bottom: 26, trailing: 38))
            VStack(alignment: .trailing, spacing: 14) {
                if pairAgain != nil { Button("Pair again") { asksToPair = true }.focused($focused, equals: "pair") }
                if !snapshot.sent.isEmpty { Button("Sent to your TV") { open(.sent, "sent") }.focused($focused, equals: "sent") }
                Button("Change background") { open(.background, "background") }.focused($focused, equals: "background")
            }
            .buttonStyle(PillButtonStyle())
            .padding(EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 38))
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(width: 1090, height: 560)
        .clipShape(.rect(cornerRadius: 16))
        .focusSection()
    }

    @ViewBuilder private var welcome: some View {
        if let name = snapshot.firstName?.uppercased() {
            PixelText("WELCOME,", "\(name).", size: 170, lineHeight: 0.89, glows: true).frame(maxWidth: 700, alignment: .leading)
        } else {
            PixelText("WELCOME.", size: 170, lineHeight: 0.89, glows: true).frame(maxWidth: 640, alignment: .leading)
        }
    }

    private var agents: some View {
        Panel(width: 650, height: 560, color: .paper, text: .ink) {
            Text("Agents")
            if let agents = snapshot.agents.value {
                Text(agents.summary).font(.text(44, .medium)).padding(.top, 14)
                Spacer(minLength: 16)
                Questions(agents: agents, now: now, limit: 2, size: 27, hasLines: true)
            } else {
                NotConnected(source: snapshot.agents)
            }
        }
    }

    private var earned: some View {
        Panel(width: 370, height: 380, color: .blue) {
            Text("Earned this month")
            if let earnings = snapshot.earnings.value {
                PixelText(earnings.month.main, size: 90).padding(.top, 22)
                if let others = earnings.month.others { Text(others).lineLimit(1).padding(.top, 14) }
                Spacer()
                HStack { Text("MRR"); Spacer(); Text(earnings.recurring.main) }
                if let others = earnings.recurring.others { Text(others).lineLimit(1).frame(maxWidth: .infinity, alignment: .trailing) }
            } else {
                NotConnected(source: snapshot.earnings)
            }
        }
    }

    private var followers: some View {
        Panel(width: 290, height: 380, color: .peach, text: .ink) {
            Text("Followers on X")
            if let x = snapshot.x.value {
                PixelText(x.followers.formatted(.number.locale(.app)), size: 90).padding(.top, 22)
                Spacer()
                if let new = x.newThisWeek(now: now) { Text(new < 0 ? "\(-new) fewer\nthis week" : "\(new) new\nthis week") }
            } else {
                NotConnected(source: snapshot.x)
            }
        }
    }

    private var week: some View {
        Panel(width: 410, height: 380) {
            Text("This week")
            let events = snapshot.calendar.value?.thisWeek(now: now) ?? []
            if events.isEmpty {
                NotConnected(source: snapshot.calendar, empty: "Nothing planned")
            } else {
                Spacer()
                EventRows(events: Array(events.prefix(5)), now: now)
            }
        }
    }

    private var usage: some View {
        Panel(width: 310, height: 380) {
            Text("AI usage")
            if let meters = snapshot.usage.value?.meters, !meters.isEmpty {
                Spacer()
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(meters.prefix(3)) { meter in
                        HStack(spacing: 20) {
                            UsageSquares(percent: meter.percent, size: 5, pitch: 7)
                            VStack(alignment: .leading, spacing: 0) {
                                Text("\(meter.percent)%").font(.text(27, .medium))
                                Text(meter.name).lineLimit(1).opacity(0.64)
                            }
                        }
                    }
                }
            } else {
                NotConnected(source: snapshot.usage, empty: "No limits yet")
            }
        }
    }
}

private extension Agents {
    var summary: String {
        switch questions.count {
        case 0: running.isEmpty ? "All quiet" : "\(running.count) working,\nnone need you"
        case 1: "One of them\nneeds you"
        default: "\(questions.count.spelledOut) of them\nneed you"
        }
    }
}

private struct Panel<Content: View>: View {
    let width: CGFloat
    let height: CGFloat
    var color = Color.panel
    var text = Color.paper
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(EdgeInsets(top: 34, leading: 38, bottom: 32, trailing: 34))
            .frame(width: width, height: height, alignment: .topLeading)
            .background(color)
            .foregroundStyle(text)
            .multilineTextAlignment(.leading)
    }
}
