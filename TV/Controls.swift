import Core
import SwiftUI

extension EnvironmentValues {
    @Entry var goBack: @MainActor @Sendable () -> Void = {}
    @Entry var refresh = Refreshing()
    @Entry var calendarSwitch = CalendarSwitch()
    /// Set while the Mac is away.
    @Entry var status: String?
    @Entry var temperature: String?
}

struct Refreshing {
    var isRunning = false
    var result: String?
    var start: @MainActor (Refresh) -> Void = { _ in }
}

/// Chooses calendars on the Mac.
struct CalendarSwitch {
    var isAway = false
    var set: @MainActor (_ id: SharedCalendar.ID, _ isOn: Bool) -> Void = { _, _ in }
}

struct RefreshButton: View {
    let part: Refresh
    @Environment(\.refresh) private var refresh

    var body: some View {
        Button(refresh.isRunning ? "Refreshing" : "Refresh") { refresh.start(part) }
    }
}

extension RectangleCornerRadii {
    static func all(_ radius: CGFloat) -> RectangleCornerRadii {
        RectangleCornerRadii(topLeading: radius, bottomLeading: radius, bottomTrailing: radius, topTrailing: radius)
    }
}

private struct FocusRing: ViewModifier {
    let isFocused: Bool
    let corners: RectangleCornerRadii
    var scale: CGFloat = 1.02
    var gap: CGFloat = 8.5
    var width: CGFloat = 5

    func body(content: Content) -> some View {
        content
            .clipShape(.rect(cornerRadii: corners))
            .overlay { UnevenRoundedRectangle(cornerRadii: corners).inset(by: -gap).stroke(Color.paper, lineWidth: isFocused ? width : 0) }
            .shadow(color: Color(red: 147 / 255, green: 163 / 255, blue: 242 / 255).opacity(isFocused ? 0.5 : 0), radius: 35)
            .scaleEffect(isFocused ? scale : 1)
            .animation(.easeOut(duration: 0.18), value: isFocused)
    }
}

struct CardButtonStyle: ButtonStyle {
    var corners = RectangleCornerRadii.all(16)
    var scale: CGFloat = 1.02
    /// How far the card is drawn above the area that takes focus.
    var reachAbove: CGFloat = 0
    @Environment(\.isFocused) private var isFocused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(FocusRing(isFocused: isFocused, corners: corners, scale: scale))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .padding(.top, -reachAbove)
    }
}

/// For texts that lie on the background without a card of their own.
struct TextButtonStyle: ButtonStyle {
    @Environment(\.isFocused) private var isFocused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(14)
            .background(Color.ink.opacity(isFocused ? 0.5 : 0))
            .modifier(FocusRing(isFocused: isFocused, corners: .all(12), scale: 1, gap: 0, width: 4))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .padding(-14)
    }
}

/// For cards that can be read one by one but do not open anything.
private struct ReadableCard: ViewModifier {
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .combine)
            .modifier(FocusRing(isFocused: isFocused, corners: .all(16), scale: 1))
            .zIndex(isFocused ? 1 : 0)
            .focusable()
            .focused($isFocused)
    }
}

extension View {
    func readableCard() -> some View { modifier(ReadableCard()) }
}

struct PillButtonStyle: ButtonStyle {
    var height: CGFloat = 64
    var color = Color.ink.opacity(0.62)
    var text = Color.paper
    var focusedColor = Color.paper
    var focusedText = Color.ink
    var width: CGFloat?
    @Environment(\.isFocused) private var isFocused

    static func large(width: CGFloat? = nil) -> PillButtonStyle { PillButtonStyle(height: 104, color: .raised, width: width) }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.text(height > 100 ? 31 : 27, .medium))
            .lineLimit(1)
            .padding(.horizontal, height > 100 ? 44 : 30)
            .frame(width: width, height: height, alignment: .leading)
            .background(isFocused ? focusedColor : color, in: .capsule)
            .foregroundStyle(isFocused ? focusedText : text)
            .modifier(FocusRing(isFocused: isFocused && height > 100, corners: .all(height / 2), scale: 1))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

struct Chevron: Shape {
    var points: [CGPoint]
    static let back = Chevron(points: [CGPoint(x: 15, y: 4), CGPoint(x: 7, y: 12), CGPoint(x: 15, y: 20)])
    static let down = Chevron(points: [CGPoint(x: 4, y: 9), CGPoint(x: 12, y: 17), CGPoint(x: 20, y: 9)])

    func path(in rect: CGRect) -> Path { Path { $0.addLines(points) } }

    var drawn: some View {
        stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)).frame(width: 24, height: 24)
    }
}

struct BackButton: View {
    var label = "Home"
    var isOnLight = false
    @Environment(\.goBack) private var goBack

    var body: some View {
        Button { goBack() } label: {
            HStack(spacing: 14) {
                Chevron.back.drawn
                Text(label)
            }
            .padding(.leading, -8)
        }
        .buttonStyle(PillButtonStyle(
            color: isOnLight ? .ink.opacity(0.1) : .paper.opacity(0.16), text: isOnLight ? .ink : .paper,
            focusedColor: isOnLight ? .ink : .paper, focusedText: isOnLight ? .paper : .ink
        ))
        .accessibilityLabel("Back to \(label.lowercased())")
    }
}

/// With the temperature before it when a place is chosen.
struct Time: View {
    let now: Date
    @Environment(\.temperature) private var temperature

    var body: some View {
        HStack(spacing: 20) {
            if let temperature { Text(temperature) }
            Text(now.clock)
        }
    }
}

/// The time at the top right, and under it what is wrong, if anything.
struct Clock: View {
    let now: Date
    var note: String?
    @Environment(\.status) private var status

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Time(now: now)
            ForEach([status, note].compactMap(\.self), id: \.self) { Text($0).opacity(0.64) }
        }
        .lineLimit(1)
        .frame(width: 800, alignment: .trailing)
        .placed(x: 1040, y: 60)
    }
}

struct Segments: View {
    let filled: Int
    let count: Int
    var empty = 0.17

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<max(count, 1), id: \.self) { Rectangle().opacity($0 < filled ? 1 : empty) }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}
