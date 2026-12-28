import Foundation

/// The parts of the home screen that can be turned off and moved.
public enum HomePart: String, Codable, CaseIterable, Sendable {
    case agents, earned, mrr, followers, views, week, usage, vision

    public enum Area: CaseIterable, Sendable { case numbers, blocks, pictures }

    public var area: Area {
        switch self {
        case .earned, .mrr, .followers, .views: .numbers
        case .agents, .week, .usage: .blocks
        case .vision: .pictures
        }
    }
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

    /// Always every part, each once, area by area.
    public private(set) var items: [Item]

    /// Parts that are not in the list come at their usual place, turned on.
    public init(items: [Item]) {
        self.items = HomePart.Area.allCases.flatMap { area in
            var all: [Item] = []
            for item in items where item.part.area == area && !all.contains(where: { $0.part == item.part }) { all.append(item) }
            var place = 0
            for part in HomePart.allCases where part.area == area {
                if let index = all.firstIndex(where: { $0.part == part }) { place = index + 1 } else {
                    all.insert(Item(part), at: place)
                    place += 1
                }
            }
            return all
        }
    }

    private enum CodingKeys: CodingKey { case items }

    /// Leaves out parts that only a newer version knows.
    public init(from decoder: any Decoder) throws {
        struct Saved: Decodable {
            var part: String?
            var isOn: Bool?
        }
        let saved = try decoder.container(keyedBy: CodingKeys.self).decode([Saved].self, forKey: .items)
        self.init(items: saved.compactMap { saved in saved.part.flatMap(HomePart.init).map { Item($0, isOn: saved.isOn ?? true) } })
    }

    public static let standard = HomeLayout(items: [])

    public func items(in area: HomePart.Area) -> [Item] { items.filter { $0.part.area == area } }
    public func shown(in area: HomePart.Area) -> [HomePart] { items(in: area).filter(\.isOn).map(\.part) }
    public var shown: [HomePart] { items.filter(\.isOn).map(\.part) }
    public func shows(_ part: HomePart) -> Bool { shown.contains(part) }

    public mutating func set(_ part: HomePart, isOn: Bool) {
        for index in items.indices where items[index].part == part { items[index].isOn = isOn }
    }

    /// Moves a part to that place among the parts of its area.
    public mutating func move(_ part: HomePart, to place: Int) {
        var moved = items(in: part.area)
        guard let from = moved.firstIndex(where: { $0.part == part }) else { return }
        let item = moved.remove(at: from)
        moved.insert(item, at: min(max(place, 0), moved.count))
        for (index, item) in zip(items.indices.filter { items[$0].part.area == part.area }, moved) { items[index] = item }
    }
}

extension Snapshot {
    /// Without what only turned-off parts would show.
    public var forHome: Snapshot {
        let home = home ?? .standard
        func isOff(_ parts: HomePart...) -> Bool { !parts.contains(where: home.shows) }
        var snapshot = self
        if isOff(.agents) { snapshot.agents = .notConnected }
        if isOff(.usage) { snapshot.usage = .notConnected }
        // Two numbers open the same screen, which needs all of it.
        if isOff(.earned, .mrr) { snapshot.earnings = .notConnected }
        if isOff(.followers, .views) { snapshot.x = .notConnected }
        if isOff(.week) { (snapshot.calendar, snapshot.calendars) = (.notConnected, nil) }
        if isOff(.vision) { snapshot.vision = .notConnected }
        return snapshot
    }
}
