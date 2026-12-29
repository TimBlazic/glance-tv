import Core
import SwiftUI

struct UsageView: View {
    let source: Source<Usage>
    let now: Date
    @FocusState private var focused: String?

    var body: some View {
        let usage = source.value.map { value in
            var value = value
            value.meters = value.meters(now: now)
            return value
        }
        let tools = Array((usage?.tools ?? []).prefix(2))
        ZStack(alignment: .topLeading) {
            PhotoHeader(landscape: .rider, top: 20, height: 522)
            PixelText("AI USAGE", size: 130, glows: true).placed(x: 292, y: 64)
            Clock(now: now, note: tools.isEmpty ? nil : source.note(now: now))
            if let usage {
                HStack(spacing: 36) {
                    ForEach(Array(tools.enumerated()), id: \.element) { index, tool in
                        card(usage, tool, index == 0 ? .paper : .blue, index == 0 ? .ink : .paper).focused($focused, equals: tool)
                    }
                }
                .placed(x: 80, y: 250)
                .focusSection()
                if tools.isEmpty {
                    Message(title: source.problem ?? "No limits yet", detail: "Open Claude limits in \(Bundle.main.appName) on your Mac to see what to do.")
                        .placed(x: 80, y: 284, width: 920)
                }
                shares(usage.projects).placed(x: tools.count < 2 ? 1080 : 1390, y: 284, width: tools.count < 2 ? 760 : 450)
            } else {
                Message(title: source.problem ?? "Not connected", detail: "Open \(Bundle.main.appName) on your Mac to connect it.").placed(x: 80, y: 276)
            }
            BackButton().placed(x: 80, y: 78)
        }
        .screen()
        .defaultFocus($focused, tools.first, priority: .userInitiated)
    }

    private func card(_ usage: Usage, _ tool: String, _ color: Color, _ text: Color) -> some View {
        let week = usage.meter(tool, .week), hours = usage.meter(tool, .fiveHours)
        return VStack(alignment: .leading, spacing: 0) {
            Text(tool)
            if let main = week ?? hours {
                PixelText("\(main.percent)%", size: 180).padding(.top, 26)
                Text(week == nil ? "of the 5 hour limit used" : "of the weekly limit used").padding(.top, 30)
                UsageSquares(percent: main.percent, size: 17, pitch: 22, color: text).padding(.top, 24)
                if let resets = main.resets { Text("Starts over \(reset(resets))").padding(.top, 12) }
            }
            Spacer()
            if let read = week?.read { Text("Last update \(read.recentDay(now: now)) \(read.clock)") }
            if week != nil, let hours {
                HStack { Text("Last 5 hours").font(.text(27, .medium)); Spacer(); Text("\(hours.percent)%") }
                Segments(filled: Int((Double(hours.percent) * 0.24).rounded(.up)), count: 24).padding(.top, 9)
                if let resets = hours.resets { Text("Starts over \(reset(resets))").padding(.top, 12) }
            }
        }
        .padding(EdgeInsets(top: 34, leading: 38, bottom: 34, trailing: 38))
        .frame(width: 600, height: 770, alignment: .topLeading)
        .background(color)
        .foregroundStyle(text)
        .readableCard()
    }

    private func reset(_ date: Date) -> String {
        if Calendar.current.isDate(date, inSameDayAs: now) { return "at \(date.clock)" }
        return date.timeIntervalSince(now) < 86_400 ? "tomorrow at \(date.clock)" : "on \(date.dayName)"
    }

    private func shares(_ projects: [Usage.Share]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Used most this week").padding(.bottom, 10)
            ForEach(projects.prefix(5)) { share in
                VStack(alignment: .leading, spacing: 0) {
                    HStack { Text(share.project).font(.text(27, .medium)); Spacer(); Text("\(share.percent)%") }
                    Text(share.tool).opacity(0.64)
                }
                .lineLimit(1)
                .padding(.vertical, 17)
                .overlay(alignment: .bottom) { Color.paper.opacity(0.15).frame(height: 1) }
            }
            if projects.isEmpty { Text("Nothing yet").opacity(0.64) }
        }
    }
}
