import Core
import SwiftUI

struct PanelsView: View {
    let snapshot: Snapshot
    let status: String?
    let now: Date
    var pairAgain: (() -> Void)?
    @State private var asksToPair = false
    @FocusState private var isOnAgents: Bool
    @Environment(\.pictureURL) private var pictureURL

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 20) {
                hero
                agents.focused($isOnAgents)
            }
            HStack(spacing: 20) {
                HStack(spacing: 0) { earned; followers }
                HStack(spacing: 20) { week; usage; vision }
            }
        }
        .padding(EdgeInsets(top: 60, leading: 80, bottom: 60, trailing: 80))
        .screen()
        .defaultFocus($isOnAgents, true, priority: .userInitiated)
        .confirmationDialog("Pair with a Mac again?", isPresented: $asksToPair) {
            Button("Show a new code", role: .destructive) { pairAgain?() }
        } message: {
            Text("This Apple TV forgets the Mac it is paired with and everything that Mac sent.")
        }
    }

    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let picture = snapshot.background.value, let image = Image(file: pictureURL.url(picture)) {
                    image.resizable().scaledToFill()
                } else {
                    Backdrop(name: "valley")
                }
            }
            .frame(width: 1090, height: 560)
            LinearGradient(colors: [.ink.opacity(0), .ink.opacity(0.85)], startPoint: UnitPoint(x: 0, y: 0.36), endPoint: .bottom)
            HStack(alignment: .top) {
                Text(status ?? now.fullDay)
                Spacer()
                Text(now.clock)
            }
            .padding(EdgeInsets(top: 34, leading: 38, bottom: 0, trailing: 38))
            .frame(maxHeight: .infinity, alignment: .top)
            welcome.padding(EdgeInsets(top: 0, leading: 38, bottom: 26, trailing: 38))
            if pairAgain != nil {
                Button("Pair again") { asksToPair = true }
                    .buttonStyle(PillButtonStyle())
                    .padding(EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 38))
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .frame(width: 1090, height: 560)
        .clipShape(.rect(cornerRadius: 16))
        .focusSection()
    }

    @ViewBuilder private var welcome: some View {
        if let name = snapshot.firstName?.uppercased() {
            PixelText("WELCOME,", "\(name).", size: 170, lineHeight: 0.89, glows: true)
        } else {
            PixelText("WELCOME.", size: 170, lineHeight: 0.89, glows: true)
        }
    }

    private var agents: some View {
        Panel(width: 650, height: 560, color: .paper, text: .ink) {
            Text("Agents")
            if let agents = snapshot.agents.value {
                Text(agents.summary).font(.text(44, .medium)).padding(.top, 6)
                Spacer(minLength: 16)
                Questions(agents: agents, now: now, limit: 2, hasLines: true)
            } else {
                NotConnected(source: snapshot.agents)
            }
        }
    }

    private var earned: some View {
        Panel(width: 370, height: 380, color: .blue, corners: .init(topLeading: 16, bottomLeading: 16)) {
            Text("Earned this month")
            if let earnings = snapshot.earnings.value {
                PixelText(earnings.month.main, size: 90).padding(.top, 20)
                if let others = earnings.month.others { Text(others).lineLimit(1) }
                Spacer()
                Text("MRR \(earnings.recurring.main)")
                if let others = earnings.recurring.others { Text(others).lineLimit(1) }
            } else {
                NotConnected(source: snapshot.earnings)
            }
        }
    }

    private var followers: some View {
        Panel(width: 290, height: 380, color: .peach, text: .ink, corners: .init(bottomTrailing: 16, topTrailing: 16)) {
            Text("Followers on X")
            if let x = snapshot.x.value {
                PixelText(x.followers.formatted(.number.locale(.app)), size: 90).padding(.top, 20)
                Spacer()
                if let new = x.newThisWeek(now: now) { Text(new < 0 ? "\(-new) fewer\nthis week" : "\(new) new\nthis week") }
            } else {
                NotConnected(source: snapshot.x)
            }
        }
    }

    private var week: some View {
        Panel(width: 410, height: 380) {
            Text("This week").padding(.bottom, 20)
            let events = snapshot.calendar.value?.thisWeek(now: now) ?? []
            if events.isEmpty { NotConnected(source: snapshot.calendar, empty: "Nothing planned") } else { EventRows(events: Array(events.prefix(5)), now: now) }
        }
    }

    private var usage: some View {
        Panel(width: 310, height: 380) {
            Text("AI usage").padding(.bottom, 14)
            if let meters = snapshot.usage.value, !meters.isEmpty {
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
                NotConnected(source: snapshot.usage, empty: "No limits to show")
            }
        }
    }

    private var vision: some View {
        VisionBoard(source: snapshot.vision, size: CGSize(width: 158, height: 188), gap: 4, radius: 0)
            .clipShape(.rect(cornerRadius: 16))
            .modifier(FocusRing(corners: .init(topLeading: 16, bottomLeading: 16, bottomTrailing: 16, topTrailing: 16)))
    }
}

private extension Agents {
    var summary: String {
        switch questions.count {
        case 0: working == 0 ? "All quiet" : "\(working) working, none need you"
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
    var corners = RectangleCornerRadii(topLeading: 16, bottomLeading: 16, bottomTrailing: 16, topTrailing: 16)
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(EdgeInsets(top: 30, leading: 34, bottom: 30, trailing: 24))
            .frame(width: width, height: height, alignment: .topLeading)
            .background(color)
            .foregroundStyle(text)
            .clipShape(.rect(cornerRadii: corners))
            .modifier(FocusRing(corners: corners))
    }
}

private struct FocusRing: ViewModifier {
    let corners: RectangleCornerRadii
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .combine)
            .overlay { UnevenRoundedRectangle(cornerRadii: corners).inset(by: -8).stroke(Color.paper, lineWidth: isFocused ? 5 : 0) }
            .shadow(color: Color(red: 147 / 255, green: 163 / 255, blue: 242 / 255).opacity(isFocused ? 0.5 : 0), radius: 35)
            .scaleEffect(isFocused ? 1.02 : 1)
            .zIndex(isFocused ? 1 : 0)
            .focusable()
            .focused($isFocused)
            .animation(.easeOut(duration: 0.18), value: isFocused)
    }
}

private struct PillButtonStyle: ButtonStyle {
    @Environment(\.isFocused) private var isFocused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 30)
            .frame(height: 64)
            .background(isFocused ? Color.paper : .ink.opacity(0.62), in: .capsule)
            .foregroundStyle(isFocused ? Color.ink : .paper)
    }
}
