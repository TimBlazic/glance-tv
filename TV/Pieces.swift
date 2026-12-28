import Core
import SwiftUI

struct FineGrid: View {
    var body: some View {
        Canvas { context, size in
            var lines = Path()
            for x in stride(from: 0, to: size.width, by: 4) { lines.addRect(CGRect(x: x, y: 0, width: 1, height: size.height)) }
            context.fill(lines, with: .color(.ink.opacity(0.05)))
            var rows = Path()
            for y in stride(from: 3, to: size.height, by: 4) { rows.addRect(CGRect(x: 0, y: y, width: size.width, height: 1)) }
            context.fill(rows, with: .color(.ink.opacity(0.075)))
        }
        .allowsHitTesting(false)
    }
}

struct UsageSquares: View {
    let percent: Int
    let size: CGFloat
    let pitch: CGFloat
    var color = Color.paper

    var body: some View {
        Canvas { context, _ in
            for index in 0..<100 {
                let square = CGRect(x: CGFloat(index % 10) * pitch, y: CGFloat(9 - index / 10) * pitch, width: size, height: size)
                context.fill(Path(square), with: .color(color.opacity(index < percent ? 1 : 0.2)))
            }
        }
        .frame(width: pitch * 9 + size, height: pitch * 9 + size)
        .accessibilityHidden(true)
    }
}

struct VisionBoard: View {
    let source: Source<Vision>
    let size: CGSize
    let gap: CGFloat
    let radius: CGFloat
    @Environment(\.pictureURL) private var pictureURL

    var body: some View {
        let pictures = (source.value?.goals ?? []).prefix(4).map(\.picture)
        if pictures.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("Vision board")
                NotConnected(source: source, empty: "No pictures yet")
            }
            .frame(width: size.width * 2 + gap, height: size.height * 2 + gap)
            .background(Color.panel, in: .rect(cornerRadius: radius))
        } else {
            VStack(spacing: gap) {
                ForEach(rows(pictures.count), id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach(row, id: \.self) { index in
                            Color.raised
                                .overlay { Image(file: pictureURL.url(pictures[index]), side: 480)?.resizable().scaledToFill() }
                                .clipShape(.rect(cornerRadius: radius))
                        }
                    }
                }
            }
            .frame(width: size.width * 2 + gap, height: size.height * 2 + gap)
            .contentShape(.rect)
            .accessibilityElement()
            .accessibilityLabel("Vision board")
        }
    }

    private func rows(_ count: Int) -> [[Int]] {
        switch count {
        case 1: [[0]]
        case 2: [[0], [1]]
        case 3: [[0, 1], [2]]
        default: [[0, 1], [2, 3]]
        }
    }
}

struct NotConnected<Value: Codable & Equatable & Sendable>: View {
    let source: Source<Value>
    var empty = ""

    var body: some View {
        Text(source.problem ?? (source.value == nil ? "Not connected" : empty)).opacity(0.64)
    }
}

extension Source {
    /// Why the numbers may be old, or nil when they are fresh.
    func note(now: Date, freshFor limit: TimeInterval = 3_600) -> String? {
        guard value != nil, let updated else { return nil }
        let time = "\(updated.recentDay(now: now)) \(updated.clock)"
        if let problem { return "\(problem), last update \(time)" }
        return now.timeIntervalSince(updated) > limit ? "Last update \(time)" : nil
    }
}

struct EventRows: View {
    let events: [CalendarEvent]
    let now: Date

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 11) {
            ForEach(events) { event in
                GridRow {
                    Text(max(event.start, Calendar.current.startOfDay(for: now)).dayLabel(now: now)).fixedSize().opacity(0.64)
                    Text(event.isAllDay ? "All day" : event.start.clock).fixedSize()
                    Text(event.title).frame(maxWidth: .infinity, alignment: .leading)
                }
                .lineLimit(1)
            }
        }
    }
}

struct Questions: View {
    let agents: Agents
    let now: Date
    let limit: Int
    var size: CGFloat = 31

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(agents.questions.prefix(limit)) { question in
                VStack(alignment: .leading, spacing: 6) {
                    Text(question.text).font(.text(size, .medium)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Text("\(question.project), \(question.tool), \(question.age(now: now))").lineLimit(1).opacity(0.64)
                }
            }
            if agents.questions.isEmpty {
                ForEach(agents.running.prefix(3)) { job in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(job.project).font(.text(size, .medium))
                        Text(job.text).opacity(0.64)
                    }
                    .lineLimit(1)
                }
            }
        }
    }
}

extension View {
    /// The pictures that come with the app have dots of their own, so the grid is left out where one fills the screen.
    func screen(hasGrid: Bool = true) -> some View {
        frame(width: 1920, height: 1080, alignment: .topLeading)
            .background(Color.ink)
            .overlay { if hasGrid { FineGrid() } }
            .clipped()
            .font(.text(27))
            .foregroundStyle(Color.paper)
    }

    /// Lets the remote find a small button from anywhere above or below it. Goes before placed, which moves only what is seen.
    func acrossTheScreen(alignment: Alignment = .leading) -> some View {
        frame(width: 1760, alignment: alignment).focusSection()
    }

    func placed(x: CGFloat, y: CGFloat, width: CGFloat? = nil, height: CGFloat? = nil) -> some View {
        frame(width: width, height: height, alignment: .topLeading).offset(x: x, y: y)
    }
}

extension Agents.Question {
    func age(now: Date) -> String { isGuess ? "quiet for \(asked.length(now: now))" : asked.ago(now: now) }
}
