import Core
import SwiftUI

struct HorizonView: View {
    let snapshot: Snapshot
    let now: Date
    var pairAgain: (() -> Void)?
    let start: String
    let open: (Screen, String) -> Void
    @State private var asksToPair = false
    @FocusState private var focused: String?
    @AppStorage(Background.key) private var background = Background.standard
    @Environment(\.refresh) private var refresh
    @Environment(\.status) private var status
    @Environment(\.pictureURL) private var pictureURL

    var body: some View {
        ZStack(alignment: .topLeading) {
            photo
            if ![.standard, .landscape(.earth)].contains(background) {
                LinearGradient(stops: [
                    .init(color: .ink.opacity(0.7), location: 0), .init(color: .ink.opacity(0.6), location: 0.6), .init(color: .ink.opacity(0), location: 1),
                ], startPoint: .top, endPoint: .bottom).placed(x: 0, y: 0, width: 1920, height: 520)
            }
            LinearGradient(colors: [.dusk.opacity(0), .dusk], startPoint: .top, endPoint: .bottom).placed(x: 0, y: 560, width: 1920, height: 190)
            LinearGradient(stops: [.init(color: .dusk, location: 0), .init(color: .ink, location: 0.7)], startPoint: .top, endPoint: .bottom)
                .placed(x: 0, y: 740, width: 1920, height: 340)

            greeting.placed(x: 80, y: 64)
            VStack(alignment: .trailing, spacing: 0) {
                Text(now.fullDay)
                Text(now.clock)
                if let status { Text(status).opacity(0.64) }
            }
            .frame(width: 700, alignment: .trailing)
            .placed(x: 1140, y: 60)
            pills.placed(x: 80, y: 340)
            // As wide as the numbers below it, so that up from any of them leads to the pictures.
            item("vision", .vision, CardButtonStyle(corners: .all(10))) {
                VisionBoard(source: snapshot.vision, size: CGSize(width: 210, height: 140), gap: 10, radius: 10)
            }
            .frame(width: 910, alignment: .trailing)
            .focusSection()
            .placed(x: 930, y: 176)

            item("agents", .agents, CardButtonStyle(corners: .all(26))) { agents }.placed(x: 80, y: 596)
            HStack(alignment: .top, spacing: 40) {
                item("earned", .earned) { number("Earned this month", snapshot.earnings.value?.month.main, detail: snapshot.earnings.value?.month.others, problem: snapshot.earnings.problem) }
                item("mrr", .earned) { number("MRR", snapshot.earnings.value?.recurring.main, detail: snapshot.earnings.value?.recurring.others, problem: snapshot.earnings.problem) }
                item("x", .x) { number("Followers on X", snapshot.x.value?.followers.formatted(.number.locale(.app)), problem: snapshot.x.problem) }
            }
            .placed(x: 930, y: 600, width: 910)
            item("week", .week) { week.frame(width: 440, alignment: .leading) }.placed(x: 930, y: 780)
            item("usage", .usage) { usage.frame(width: 410, alignment: .leading) }.placed(x: 1430, y: 780)
        }
        .screen()
        .defaultFocus($focused, start, priority: .userInitiated)
        .task { focused = start }
        .confirmationDialog("Pair with a Mac again?", isPresented: $asksToPair) {
            Button("Show a new code", role: .destructive) { pairAgain?() }
        } message: {
            Text("This Apple TV forgets the Mac it is paired with and everything that Mac sent.")
        }
    }

    private func item(_ id: String, _ screen: Screen, _ style: some ButtonStyle = TextButtonStyle(), @ViewBuilder content: () -> some View) -> some View {
        Button { open(screen, id) } label: { content().multilineTextAlignment(.leading) }
            .buttonStyle(style)
            .focused($focused, equals: id)
            .zIndex(focused == id ? 1 : 0)
    }

    private var pills: some View {
        HStack(spacing: 28) {
            buttons
            if let result = refresh.result { Text(result).lineLimit(1) }
        }
        .frame(width: 1300, height: 64, alignment: .leading)
    }

    private var buttons: some View {
        HStack(spacing: 14) {
            Button("Change background") { open(.background, "background") }.focused($focused, equals: "background")
            if !snapshot.sent.isEmpty { Button("Sent to your TV") { open(.sent, "sent") }.focused($focused, equals: "sent") }
            if pairAgain != nil {
                Button("Pair again") { asksToPair = true }.focused($focused, equals: "pair")
            } else {
                RefreshButton(part: .all).focused($focused, equals: "refresh")
            }
        }
        .buttonStyle(PillButtonStyle(color: .ink.opacity(0.5)))
        .focusSection()
    }

    @ViewBuilder private var photo: some View {
        switch background {
        case .standard, .landscape(.earth): Backdrop(.earth).frame(width: 1920, height: 1080).offset(y: -330)
        case .landscape(let landscape): Backdrop(landscape).frame(width: 1920, height: 1080).offset(y: -120)
        case .own: Backdrop(url: snapshot.ownBackground.flatMap(pictureURL.url) ?? Landscape.earth.url).frame(width: 1920, height: 1080).offset(y: -120)
        }
    }

    @ViewBuilder private var greeting: some View {
        let name = snapshot.firstName?.uppercased()
        switch Calendar.current.component(.hour, from: now) {
        case 5..<12: headline("GOOD", "MORNING", name, ".")
        case 12..<18: headline("GOOD", "AFTERNOON", name, ".")
        case 18..<22: headline("GOOD", "EVENING", name, ".")
        default: headline("BURNING THE", "MIDNIGHT OIL", name, "?")
        }
    }

    private func headline(_ first: String, _ second: String, _ name: String?, _ end: String) -> some View {
        PixelText(first, second + (name.map { ", \($0)" } ?? "") + end, size: 130, lineHeight: 0.94, glows: true)
            .frame(maxWidth: 1240, alignment: .leading)
    }

    private var agents: some View {
        VStack(alignment: .leading, spacing: 26) {
            HStack {
                Text(snapshot.agents.value.map { $0.questions.isEmpty ? "No agent needs you" : "Agents need you" } ?? "Agents")
                Spacer()
                if let running = snapshot.agents.value?.running.count, running > 0 { Text("\(running) working").opacity(0.64) }
            }
            if let agents = snapshot.agents.value {
                Questions(agents: agents, now: now, limit: 2)
            } else {
                NotConnected(source: snapshot.agents)
            }
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 34, leading: 38, bottom: 34, trailing: 38))
        .frame(width: 780, height: 424)
        .background(Color.paper, in: .rect(cornerRadius: 26))
        .foregroundStyle(Color.ink)
    }

    private func number(_ label: String, _ value: String?, detail: String? = nil, problem: String?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(label).lineLimit(1)
            if let value { PixelText(value, size: 70, glows: true) } else { Text(problem ?? "Not connected").lineLimit(3).opacity(0.64) }
            if let detail { Text(detail).lineLimit(1).opacity(0.64) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var week: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("This week")
            let events = snapshot.calendar.value?.thisWeek(now: now) ?? []
            if events.isEmpty { NotConnected(source: snapshot.calendar, empty: snapshot.calendars?.isAllOff == true ? "No calendars selected" : "Nothing planned") } else { EventRows(events: Array(events.prefix(4)), now: now) }
        }
    }

    private var usage: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("AI usage")
            if let meters = snapshot.usage.value?.meters(now: now), !meters.isEmpty {
                HStack(alignment: .top, spacing: 29) {
                    ForEach(meters.prefix(3)) { meter in
                        VStack(alignment: .leading, spacing: 4) {
                            UsageSquares(percent: meter.percent, size: 9, pitch: 12).padding(.bottom, 8)
                            Text("\(meter.percent)%").font(.text(27, .medium))
                            Text(meter.name).lineLimit(1).minimumScaleFactor(0.8).opacity(0.64)
                        }
                        .frame(width: 117, alignment: .leading)
                    }
                }
            } else {
                NotConnected(source: snapshot.usage, empty: "No limits to show")
            }
        }
    }
}
