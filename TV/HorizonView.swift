import Core
import SwiftUI

struct HorizonView: View {
    let snapshot: Snapshot
    let status: String?
    let now: Date

    var body: some View {
        ZStack(alignment: .topLeading) {
            Backdrop(name: "horizon").frame(width: 1920, height: 1080).offset(y: -330)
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
            VisionBoard(source: snapshot.vision, size: CGSize(width: 210, height: 140), gap: 10, radius: 10).placed(x: 1410, y: 176)

            agents.placed(x: 80, y: 596)
            HStack(alignment: .top, spacing: 40) {
                number("Earned this month", snapshot.earnings.value?.month.main, detail: snapshot.earnings.value?.month.others)
                number("MRR", snapshot.earnings.value?.recurring.main, detail: snapshot.earnings.value?.recurring.others)
                number("Followers on X", snapshot.x.value?.followers.formatted(.number.locale(.app)))
            }
            .placed(x: 930, y: 600, width: 910)
            week.placed(x: 930, y: 780, width: 440)
            usage.placed(x: 1430, y: 780, width: 410)
        }
        .screen()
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
                if let working = snapshot.agents.value?.working, working > 0 { Text("\(working) more working").opacity(0.64) }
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

    private func number(_ label: String, _ value: String?, detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(label).lineLimit(1)
            if let value { PixelText(value, size: 70, glows: true) } else { Text("Not connected").opacity(0.64) }
            if let detail { Text(detail).lineLimit(1).opacity(0.64) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var week: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("This week")
            let events = snapshot.calendar.value?.thisWeek(now: now) ?? []
            if events.isEmpty { NotConnected(source: snapshot.calendar, empty: "Nothing planned") } else { EventRows(events: Array(events.prefix(4)), now: now) }
        }
    }

    private var usage: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("AI usage")
            if let meters = snapshot.usage.value, !meters.isEmpty {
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
