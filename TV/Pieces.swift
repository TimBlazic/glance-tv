import Core
import SwiftUI

struct Backdrop: View {
    let name: String

    var body: some View {
        if let picture = Image(file: Bundle.main.url(forResource: name, withExtension: "jpg")) {
            picture.resizable().scaledToFill()
        } else {
            LinearGradient(colors: [.ink, .blue, .dusk], startPoint: .top, endPoint: .bottom)
        }
    }
}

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

    var body: some View {
        Canvas { context, _ in
            for index in 0..<100 {
                let square = CGRect(x: CGFloat(index % 10) * pitch, y: CGFloat(9 - index / 10) * pitch, width: size, height: size)
                context.fill(Path(square), with: .color(.paper.opacity(index < percent ? 1 : 0.2)))
            }
        }
        .frame(width: pitch * 9 + size, height: pitch * 9 + size)
        .accessibilityHidden(true)
    }
}

struct VisionBoard: View {
    let source: Source<[Photo]>
    let size: CGSize
    let gap: CGFloat
    let radius: CGFloat
    @Environment(\.pictureURL) private var pictureURL

    var body: some View {
        let pictures = Array((source.value ?? []).prefix(4))
        if pictures.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("Vision board")
                NotConnected(source: source, empty: "No pictures yet")
            }
            .frame(width: size.width * 2 + gap, height: size.height * 2 + gap)
            .background(Color.panel, in: .rect(cornerRadius: radius))
        } else {
            VStack(spacing: gap) {
                ForEach([0, 2], id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach([row, row + 1], id: \.self) { index in
                            Color.raised
                                .overlay { if index < pictures.count { Image(file: pictureURL.url(pictures[index]))?.resizable().scaledToFill() } }
                                .frame(width: size.width, height: size.height)
                                .clipShape(.rect(cornerRadius: radius))
                        }
                    }
                }
            }
        }
    }
}

struct NotConnected<Value: Codable & Equatable & Sendable>: View {
    let source: Source<Value>
    var empty = ""

    var body: some View {
        Text(source.value == nil ? "Not connected" : empty).opacity(0.64)
    }
}

struct EventRows: View {
    let events: [CalendarEvent]
    let now: Date

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 11) {
            ForEach(events) { event in
                GridRow {
                    Text(event.start.dayLabel(now: now)).fixedSize().opacity(0.64)
                    Text(event.isAllDay ? "all day" : event.start.clock).fixedSize().opacity(0.64)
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
    var hasLines = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(agents.questions.prefix(limit)) { question in
                VStack(alignment: .leading, spacing: 6) {
                    if hasLines { Color.ink.opacity(0.19).frame(height: 1).padding(.bottom, 16) }
                    Text(question.text).font(.text(31, .medium)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Text("\(question.project), \(question.tool), \(question.asked.ago(now: now))").lineLimit(1).opacity(0.64)
                }
            }
        }
    }
}

extension View {
    func screen() -> some View {
        frame(width: 1920, height: 1080, alignment: .topLeading)
            .background(Color.ink)
            .overlay { FineGrid() }
            .clipped()
            .font(.text(27))
            .foregroundStyle(Color.paper)
    }

    func placed(x: CGFloat, y: CGFloat, width: CGFloat? = nil, height: CGFloat? = nil) -> some View {
        frame(width: width, height: height, alignment: .topLeading).offset(x: x, y: y)
    }
}
