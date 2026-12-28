import Foundation

/// Where every shown part of the home screen goes, on a screen of 1920 x 1080. The TV and the preview on the Mac both draw from it.
public struct HomePlan: Equatable, Sendable {
    public static let screen = CGSize(width: 1920, height: 1080)
    static let largeUsage: CGFloat = 827
    private static let left: CGFloat = 80, right: CGFloat = 1840, top: CGFloat = 600, bottom: CGFloat = 1040, cardBottom: CGFloat = 1020
    /// Labels of the numbers are this high for each line.
    public static let line: CGFloat = 36

    public private(set) var frames: [HomePart: CGRect] = [:]
    public private(set) var numberSize: CGFloat = 70
    /// The whole width that belongs to the numbers, and to the blocks below them.
    public private(set) var numbers = CGRect.zero
    public private(set) var blocks = CGRect.zero
    /// The one that has focus when there is no better choice.
    public private(set) var first: HomePart?

    public init(_ layout: HomeLayout) {
        if layout.shows(.vision) { frames[.vision] = CGRect(x: 1410, y: 176, width: 430, height: 290) }
        let numbers = layout.shown(in: .numbers), blocks = layout.shown(in: .blocks)
        first = blocks.contains(.agents) ? .agents : numbers.first ?? blocks.first ?? layout.shown.first
        var column = (x: Self.left, width: Self.right - Self.left), rest = blocks
        // At either end the agents get a tall card and everything else goes beside it. Between two others they share the row.
        if blocks.first == .agents || blocks.last == .agents {
            let isFirst = blocks.first == .agents
            frames[.agents] = CGRect(x: isFirst ? Self.left : 1060, y: 596, width: 780, height: 424)
            column = (isFirst ? 930 : Self.left, 910)
            rest.removeAll { $0 == .agents }
        }
        place(blocks: rest, column, y: numbers.isEmpty ? Self.top : 780)
        if rest.isEmpty { placeLarge(numbers, column) } else { place(numbers, column, above: rest) }
    }

    /// Two lines when the label does not fit in one.
    public func labelLines(_ part: HomePart) -> Int { part == .views && frames[part]?.width ?? 0 < 380 ? 2 : 1 }
    public var isUsageLarge: Bool { frames[.usage]?.width == Self.largeUsage }
    /// Nothing below the greeting, so the picture behind it can have the whole screen.
    public var isOpen: Bool { frames.keys.allSatisfy { $0 == .vision } }

    private mutating func place(blocks parts: [HomePart], _ column: (x: CGFloat, width: CGFloat), y: CGFloat) {
        guard !parts.isEmpty else { return }
        let height = Self.bottom - y, isWide = column.width > 910
        blocks = CGRect(x: column.x, y: y, width: column.width, height: height)
        func width(_ part: HomePart) -> CGFloat {
            switch part {
            case .agents: 780
            case .usage: height > 400 && (isWide && parts.count == 2 || parts.count == 1) ? Self.largeUsage : 410
            default: parts.count == 1 ? 700 : isWide && parts.count == 2 ? 830 : 440
            }
        }
        var x = column.x
        for part in parts {
            // The card starts a little above the texts beside it.
            frames[part] = part == .agents ? CGRect(x: x, y: y - 4, width: width(part), height: Self.cardBottom - y + 4) : CGRect(x: x, y: y, width: width(part), height: height)
            x += isWide && parts.count == 2 ? 900 : width(part) + (isWide ? 65 : 60)
        }
    }

    private mutating func place(_ parts: [HomePart], _ column: (x: CGFloat, width: CGFloat), above rest: [HomePart]) {
        guard !parts.isEmpty else { return }
        numbers = CGRect(x: column.x, y: Self.top, width: column.width, height: 176)
        let isWide = column.width > 910
        // The card below needs room for its focus ring.
        if isWide, !rest.contains(.agents) { numberSize = 90 }
        // Four beside the agents fit only when each gets what its label needs.
        let own: [HomePart: CGFloat] = [.earned: 218, .mrr: 212, .followers: 180, .views: 204]
        var x = column.x
        for (index, part) in parts.enumerated() {
            let pitch: CGFloat
            var width: CGFloat
            switch (parts.count, isWide) {
            case (4, false): (width, pitch) = (own[part]!, own[part]! + 32)
            case (3, false): (width, pitch) = ((column.width - 80) / 3, (column.width + 40) / 3)
            case (_, false):
                // The second one stands above the second block.
                let second = rest.count == 2 ? frames[rest[1]]!.minX - column.x : 500
                (width, pitch) = (410, second)
            case (4, true): (width, pitch) = (410, 450)
            case (3, true): (width, pitch) = (440, 600)
            default: (width, pitch) = (440, 900)
            }
            width = min(width, column.x + column.width - x)
            frames[part] = CGRect(x: x, y: Self.top, width: width, height: 176)
            if labelLines(part) == 2 { frames[part] = CGRect(x: x, y: Self.top - Self.line, width: width, height: 176 + Self.line) }
            if index < parts.count - 1 { x += pitch }
        }
    }

    /// With no blocks below them the numbers take their place.
    private mutating func placeLarge(_ parts: [HomePart], _ column: (x: CGFloat, width: CGFloat)) {
        guard !parts.isEmpty else { return }
        numbers = CGRect(x: column.x, y: Self.top, width: column.width, height: Self.cardBottom - Self.top)
        let columns: Int
        if column.width > 910 {
            columns = parts.count
            numberSize = [200, 150, 120, 110][parts.count - 1]
        } else {
            columns = parts.count > 2 ? 2 : 1
            numberSize = parts.count == 1 ? 150 : 100
        }
        let rows = (parts.count + columns - 1) / columns, height = 124 + numberSize * 0.8, gap: CGFloat = 12
        let width = (column.width - 40 * CGFloat(columns - 1)) / CGFloat(columns)
        // One row stands in the middle of the space, two fill it.
        let y = Self.top + max(0, (Self.cardBottom - Self.top - CGFloat(rows) * height - CGFloat(rows - 1) * gap) / 2)
        for (index, part) in parts.enumerated() {
            frames[part] = CGRect(
                x: column.x + CGFloat(index % columns) * (width + 40), y: y + CGFloat(index / columns) * (height + gap),
                width: min(width, columns == 1 ? 900 : 700), height: height
            )
        }
    }
}
