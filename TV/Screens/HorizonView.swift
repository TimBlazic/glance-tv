import Core
import SwiftUI

struct HorizonView: View {
    let snapshot: Snapshot
    let now: Date
    var pairAgain: (() -> Void)?
    let start: String
    let open: (Screen, String) -> Void
    @State private var asksToPair = false
    @State private var last = ""
    @FocusState private var focused: String?
    @AppStorage(Background.key) private var background = Background.standard
    @Environment(\.refresh) private var refresh
    @Environment(\.status) private var status
    @Environment(\.pictureURL) private var pictureURL

    private var ownURL: URL? { snapshot.ownBackground.flatMap(pictureURL.url) }
    private var showsOwn: Bool { background == .own && ownURL != nil }
    private var pulls: [PullRequest] { snapshot.pulls?.value ?? [] }
    private var layout: HomeLayout { snapshot.home ?? .standard }

    var body: some View {
        let plan = HomePlan(layout)
        ZStack(alignment: .topLeading) {
            photo(isOpen: plan.isOpen)
            if !showsOwn {
                Shade(hasGreeting: true)
            } else {
                LinearGradient(stops: [
                    .init(color: .ink.opacity(0.7), location: 0), .init(color: .ink.opacity(0.6), location: 0.6), .init(color: .ink.opacity(0), location: 1),
                ], startPoint: .top, endPoint: .bottom).placed(x: 0, y: 0, width: 1920, height: 520)
            }
            if showsOwn, !plan.isOpen {
                LinearGradient(colors: [.dusk.opacity(0), .dusk], startPoint: .top, endPoint: .bottom).placed(x: 0, y: 560, width: 1920, height: 190)
                LinearGradient(stops: [.init(color: .dusk, location: 0), .init(color: .ink, location: 0.7)], startPoint: .top, endPoint: .bottom)
                    .placed(x: 0, y: 740, width: 1920, height: 340)
            }

            greeting.placed(x: 80, y: 64)
            VStack(alignment: .trailing, spacing: 0) {
                Text(now.fullDay)
                Time(now: now)
                if let status { Text(status).opacity(0.64) }
            }
            .frame(width: 700, alignment: .trailing)
            .placed(x: 1140, y: 60)
            pills.placed(x: 80, y: 340)
            if plan.frames[.vision] != nil {
                // As wide as the numbers below it, so that up from any of them leads to the pictures.
                part(.vision, plan)
                    .frame(width: 910, alignment: .trailing)
                    .focusSection()
                    .placed(x: 930, y: 176)
            }

            if let place = plan.frames[.agents] {
                part(.agents, plan)
                    // Alone it can be found from the pictures too.
                    .frame(width: plan.frames.keys.contains { ![.agents, .vision].contains($0) } ? place.width : 1760, alignment: .leading)
                    .focusSection()
                    .placed(x: place.minX, y: place.minY)
            }
            // Each as wide as its whole row, so that up and down never miss it.
            row(plan.numbers, layout.shown(in: .numbers), plan)
            row(plan.blocks, layout.shown(in: .blocks).filter { $0 != .agents }, plan)
        }
        .screen(hasGrid: showsOwn)
        .defaultFocus($focused, target(start, plan), priority: .userInitiated)
        .task { focus(start, plan) }
        .onChange(of: focused) { if let focused { last = focused } }
        // What was turned off on the Mac may have had focus.
        .onChange(of: layout) { if !exists(last) { focus(last, plan) } }
        .confirmationDialog("Pair with a Mac again?", isPresented: $asksToPair) {
            Button("Show a new code", role: .destructive) { pairAgain?() }
        } message: {
            Text("This Apple TV forgets the Mac it is paired with and everything that Mac sent.")
        }
    }

    private func exists(_ id: String) -> Bool {
        if let part = HomePart(rawValue: id) { return layout.shows(part) }
        return switch id {
        case "background": true
        case "pulls": !pulls.isEmpty
        case "sent": !snapshot.sent.isEmpty
        case "pair": pairAgain != nil
        case "refresh": pairAgain == nil
        default: false
        }
    }

    private func target(_ id: String, _ plan: HomePlan) -> String { exists(id) ? id : plan.first?.rawValue ?? "background" }

    private func focus(_ id: String, _ plan: HomePlan) { focused = target(id, plan) }

    private func row(_ area: CGRect, _ parts: [HomePart], _ plan: HomePlan) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(parts, id: \.self) { id in
                if let place = plan.frames[id] { part(id, plan).placed(x: place.minX - area.minX, y: place.minY - area.minY) }
            }
        }
        .frame(width: area.width, height: area.height, alignment: .topLeading)
        .focusSection()
        .placed(x: area.minX, y: area.minY)
    }

    @ViewBuilder private func part(_ part: HomePart, _ plan: HomePlan) -> some View {
        let place = plan.frames[part] ?? .zero, size = plan.numberSize
        let earnings = snapshot.earnings, x = snapshot.x
        switch part {
        case .agents:
            item(part, CardButtonStyle(corners: .all(26))) { agents(place.size) }
        case .earned:
            item(part) { number("Earned in 30 days", earnings.value?.month.main, size, detail: earnings.value?.month.others, problem: earnings.problem).sized(place) }
        case .mrr:
            item(part) { number("MRR", earnings.value?.recurring.main, size, detail: earnings.value?.recurring.others, problem: earnings.problem).sized(place) }
        case .followers:
            item(part) { number("Followers on X", x.value?.followers.grouped, size, problem: x.problem).sized(place) }
        case .views:
            item(part) { views(size, lines: plan.labelLines(.views)).sized(place) }
        case .week:
            item(part) { week(Int((place.height - 41) / 47)).sized(place) }
        case .usage:
            item(part) { usage(isLarge: plan.isUsageLarge).sized(place) }
        case .vision:
            item(part, CardButtonStyle(corners: .all(10))) {
                VisionBoard(source: snapshot.vision, size: CGSize(width: 210, height: 140), gap: 10, radius: 10)
            }
        }
    }

    private func item(_ part: HomePart, _ style: some ButtonStyle = TextButtonStyle(), @ViewBuilder content: () -> some View) -> some View {
        Button { open(part.screen, part.rawValue) } label: { content().multilineTextAlignment(.leading) }
            .buttonStyle(style)
            .focused($focused, equals: part.rawValue)
            .zIndex(focused == part.rawValue ? 1 : 0)
    }

    private var pills: some View {
        HStack(spacing: 28) {
            buttons
            if let result = refresh.result { Text(result).lineLimit(1) }
        }
        .frame(width: 1300, height: 64, alignment: .leading)
        // Up to the edge of what is beside it, so that up from anywhere below leads here or to the pictures.
        .frame(width: layout.shows(.vision) ? 850 : 1760, alignment: .leading)
        .focusSection()
    }

    private var buttons: some View {
        HStack(spacing: 14) {
            Button("Change background") { open(.background, "background") }.focused($focused, equals: "background")
            if !pulls.isEmpty { Button("\(pulls.count) pull request\(pulls.count == 1 ? "" : "s")") { open(.pulls, "pulls") }.focused($focused, equals: "pulls") }
            if !snapshot.sent.isEmpty { Button("Sent to your TV") { open(.sent, "sent") }.focused($focused, equals: "sent") }
            if pairAgain != nil {
                Button("Pair again") { asksToPair = true }.focused($focused, equals: "pair")
            } else {
                RefreshButton(part: .all).focused($focused, equals: "refresh")
            }
        }
        .buttonStyle(PillButtonStyle(color: .ink.opacity(0.5)))
    }

    @ViewBuilder private func photo(isOpen: Bool) -> some View {
        switch background {
        case .landscape(let landscape): Backdrop(landscape).frame(width: 1920, height: 1080)
        case .own where ownURL != nil: Backdrop(url: ownURL).frame(width: 1920, height: 1080).offset(y: isOpen ? 0 : -120)
        case .standard, .own: Backdrop(.standard).frame(width: 1920, height: 1080)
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

    private func agents(_ size: CGSize) -> some View {
        let isLow = size.height < 400
        return VStack(alignment: .leading, spacing: isLow ? 18 : 26) {
            HStack {
                Text(snapshot.agents.value.map { $0.questions.isEmpty ? "No agent needs you" : "Agents need you" } ?? "Agents")
                Spacer()
                if let running = snapshot.agents.value?.running.count, running > 0 { Text("\(running) working").opacity(0.64) }
            }
            if let agents = snapshot.agents.value {
                Questions(agents: agents, now: now, limit: isLow ? 1 : 2)
            } else {
                NotConnected(source: snapshot.agents)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, isLow ? 26 : 34)
        .padding(.horizontal, 38)
        .frame(width: size.width, height: size.height)
        .background(Color.paper, in: .rect(cornerRadius: 26))
        .foregroundStyle(Color.ink)
    }

    private func number(_ label: String, _ value: String?, _ size: CGFloat, detail: String? = nil, problem: String?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(label).lineLimit(1)
            if let value { PixelText(value, size: size, glows: true) } else { Text(problem ?? "Not connected").lineLimit(3).opacity(0.64) }
            if let detail { Text(detail).lineLimit(1).opacity(0.64) }
        }
    }

    private func views(_ size: CGFloat, lines: Int) -> some View {
        let recent = snapshot.x.value?.recent(now: now)
        return VStack(alignment: .leading, spacing: 14) {
            Text("Views on posts, last 30 days").lineLimit(lines).minimumScaleFactor(0.8).frame(height: HomePlan.line * CGFloat(lines), alignment: .bottomLeading)
            if let recent, recent.posts > 0 {
                PixelText(recent.views.grouped, size: size, glows: true)
            } else if recent != nil {
                PixelText("-", size: size, glows: true)
                Text("No posts in 30 days").lineLimit(2).fixedSize(horizontal: false, vertical: true).opacity(0.64).padding(.top, -22)
            } else {
                Text(snapshot.x.problem ?? (snapshot.x.value == nil ? "Not connected" : "Waiting for X")).lineLimit(3).opacity(0.64)
            }
        }
    }

    private func week(_ count: Int) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("This week")
            let events = snapshot.calendar.value?.thisWeek(now: now) ?? []
            if events.isEmpty { NotConnected(source: snapshot.calendar, empty: snapshot.calendars?.isAllOff == true ? "No calendars selected" : "Nothing planned") } else { EventRows(events: Array(events.prefix(count)), now: now) }
        }
    }

    private func asOf(_ date: Date) -> String { Calendar.current.isDate(date, inSameDayAs: now) ? date.clock : "\(date.recentDay(now: now)) \(date.clock)" }

    /// Nil while everything is fresh. A meter with a time of its own is named when only that one is old.
    private func usageAge(_ meters: [UsageMeter]) -> String? {
        func isOld(_ date: Date) -> Bool { now.timeIntervalSince(date) > 20 * 60 }
        let old = meters.first { $0.read.map(isOld) ?? false }
        if meters.contains(where: { $0.read == nil }), let updated = snapshot.usage.updated, isOld(updated) {
            return "as of \(asOf(min(updated, old?.read ?? updated)))"
        }
        return old.map { "\($0.tool) as of \(asOf($0.read!))" }
    }

    private func usage(isLarge: Bool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if let meters = snapshot.usage.value?.meters(now: now), !meters.isEmpty {
                Text("AI usage\(Text(usageAge(meters).map { "  \($0)" } ?? "").foregroundStyle(.secondary))").lineLimit(1).minimumScaleFactor(0.7)
                HStack(alignment: .top, spacing: isLarge ? 62 : 29) {
                    ForEach(meters.prefix(3)) { meter in
                        VStack(alignment: .leading, spacing: 4) {
                            UsageSquares(percent: meter.percent, size: isLarge ? 18 : 9, pitch: isLarge ? 24 : 12).padding(.bottom, 8)
                            Text("\(meter.percent)%").font(.text(27, .medium))
                            Text(meter.name).lineLimit(1).minimumScaleFactor(0.8).opacity(0.64)
                        }
                        .frame(width: isLarge ? 234 : 117, alignment: .leading)
                    }
                }
            } else {
                Text("AI usage")
                NotConnected(source: snapshot.usage, empty: "No limits to show")
            }
        }
    }
}

extension HomePart {
    var screen: Screen {
        switch self {
        case .agents: .agents
        case .earned, .mrr: .earned
        case .followers, .views: .x
        case .week: .week
        case .usage: .usage
        case .vision: .vision
        }
    }
}

private extension View {
    /// As wide as its place and as high as it needs.
    func sized(_ place: CGRect) -> some View { frame(width: place.width, alignment: .leading).fixedSize(horizontal: false, vertical: true) }
}
