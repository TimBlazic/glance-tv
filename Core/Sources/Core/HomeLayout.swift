/// The parts of the home screen that can be turned off and moved.
public enum HomePart: String, Codable, CaseIterable, Sendable {
    case agents, earned, mrr, followers, views, week, usage, vision
}

/// Chosen on the Mac. The order counts within the area that a part belongs to.
public struct HomeLayout: Codable, Equatable, Sendable {
    public struct Item: Codable, Equatable, Identifiable, Sendable {
        public var part: HomePart
        public var isOn: Bool
        public var id: HomePart { part }

        public init(_ part: HomePart, isOn: Bool = true) {
            self.part = part
            self.isOn = isOn
        }
    }

    public var items: [Item]

    public init(items: [Item]) { self.items = items }

    public static let standard = HomeLayout(items: HomePart.allCases.map { Item($0) })
}
