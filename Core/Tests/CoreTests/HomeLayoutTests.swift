import Foundation
import Testing
@testable import Core

@Suite struct HomeLayoutTests {
    private func decode(_ json: String) throws -> HomeLayout { try JSONDecoder().decode(HomeLayout.self, from: Data(json.utf8)) }

    /// Every choice of parts, each with the blocks and the numbers in several orders.
    private var all: [HomeLayout] {
        let orders: [[HomePart]] = [[.agents, .week, .usage], [.agents, .usage, .week], [.week, .agents, .usage], [.week, .usage, .agents], [.usage, .week, .agents], [.usage, .agents, .week]]
        let numbers: [[HomePart]] = [[.earned, .mrr, .followers, .views], [.views, .followers, .mrr, .earned], [.mrr, .views, .earned, .followers]]
        return (0..<256).flatMap { choice in
            orders.flatMap { blocks in
                numbers.map { numbers in
                    HomeLayout(items: (blocks + numbers + [.vision]).map { .init($0, isOn: choice >> HomePart.allCases.firstIndex(of: $0)! & 1 == 1) })
                }
            }
        }
    }

    @Test func theStandardOneHasEveryPartInOrder() {
        #expect(HomeLayout.standard.shown == [.earned, .mrr, .followers, .views, .agents, .week, .usage, .vision])
        #expect(HomeLayout(items: HomePart.allCases.map { .init($0) }) == .standard)
    }

    @Test func unknownPartsAreLeftOutAndMissingOnesComeAtTheirPlace() throws {
        let layout = try decode(#"{"items":[{"part":"weather","isOn":true},{"part":"views","isOn":true},{"part":"mrr","isOn":false},{"part":"mrr","isOn":true},{"part":"usage","isOn":false},{"isOn":true}]}"#)
        #expect(layout.items(in: .numbers) == [.init(.earned), .init(.views), .init(.mrr, isOn: false), .init(.followers)])
        #expect(layout.items(in: .blocks) == [.init(.agents), .init(.week), .init(.usage, isOn: false)])
        #expect(layout.items(in: .pictures) == [.init(.vision)])
        #expect(try decode(#"{"items":[]}"#) == .standard)
    }

    @Test func orderAndChoiceSurviveSavingAndSending() throws {
        var layout = HomeLayout.standard
        layout.move(.agents, to: 2)
        layout.move(.views, to: 0)
        layout.set(.mrr, isOn: false)
        #expect(layout.shown(in: .blocks) == [.week, .usage, .agents])
        #expect(layout.shown(in: .numbers) == [.views, .earned, .followers])
        #expect(try JSONDecoder().decode(HomeLayout.self, from: JSONEncoder().encode(layout)) == layout)
        var snapshot = Snapshot(made: Date(timeIntervalSinceReferenceDate: 0))
        snapshot.home = layout
        #expect(try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(snapshot)) == snapshot)
        let old = #"{"made":0,"agents":{"notConnected":{}},"usage":{"notConnected":{}},"earnings":{"notConnected":{}},"x":{"notConnected":{}},"calendar":{"notConnected":{}},"vision":{"notConnected":{}},"sent":[]}"#
        let opened = try JSONDecoder().decode(Snapshot.self, from: Data(old.utf8))
        #expect(opened.home == nil && opened.pulls == nil && opened.weather == nil)
    }

    @Test func movesStayInTheirArea() {
        var layout = HomeLayout.standard
        layout.move(.earned, to: 99)
        layout.move(.vision, to: 5)
        layout.move(.usage, to: -3)
        #expect(layout.shown == [.mrr, .followers, .views, .earned, .usage, .agents, .week, .vision])
    }

    @Test func turnedOffPartsAreNotSent() {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        var full = Snapshot(
            made: now, firstName: "Ana", agents: .connected(updated: now, Agents(questions: [])), usage: .connected(updated: now, Usage(meters: [])),
            earnings: .connected(updated: now, Earnings(periods: [], recurring: [], subscribers: 0, latest: [])), x: .connected(updated: now, XStats(name: "Ana", handle: "ana", followers: 1)),
            calendar: .connected(updated: now, []), vision: .connected(updated: now, Vision(year: 2027, goals: [.init(picture: Photo(id: "goal"))])), ownBackground: Photo(id: "own")
        )
        full.calendars = [SharedCalendar(id: "1", name: "Home", account: "iCloud", color: 0)]
        #expect(full.forHome == full)
        for layout in all {
            full.home = layout
            let sent = full.forHome
            #expect(sent.home == layout && sent.firstName == "Ana" && sent.ownBackground == full.ownBackground)
            #expect((sent.agents.value != nil) == layout.shows(.agents))
            #expect((sent.usage.value != nil) == layout.shows(.usage))
            #expect((sent.earnings.value != nil) == (layout.shows(.earned) || layout.shows(.mrr)))
            #expect((sent.x.value != nil) == (layout.shows(.followers) || layout.shows(.views)))
            #expect((sent.calendar.value != nil) == layout.shows(.week) && (sent.calendars != nil) == layout.shows(.week))
            #expect(sent.pictures.contains(Photo(id: "goal")) == layout.shows(.vision))
        }
    }

    @Test func theStandardPlanIsWhereItAlwaysWas() {
        let plan = HomePlan(.standard)
        #expect(plan.frames[.agents] == CGRect(x: 80, y: 596, width: 780, height: 424))
        #expect(plan.frames[.week]?.origin == CGPoint(x: 930, y: 780) && plan.frames[.week]?.width == 440)
        #expect(plan.frames[.usage]?.origin == CGPoint(x: 1430, y: 780) && plan.frames[.usage]?.width == 410)
        #expect(plan.frames[.vision] == CGRect(x: 1410, y: 176, width: 430, height: 290))
        #expect(plan.frames[.earned]?.origin == CGPoint(x: 930, y: 600) && plan.numberSize == 70)
        #expect(plan.first == .agents)
    }

    @Test func everyPlanFitsTheScreenWithoutOverlaps() {
        let fixed = [CGRect(x: 80, y: 64, width: 1240, height: 240), CGRect(x: 80, y: 340, width: 1300, height: 64)]
        for layout in all {
            let plan = HomePlan(layout), names = layout.items.filter(\.isOn).map(\.part.rawValue).joined(separator: ",")
            #expect(Set(plan.frames.keys) == Set(layout.shown), "\(names)")
            #expect((plan.first == nil) == layout.shown.isEmpty, "\(names)")
            let frames = plan.frames.sorted { $0.key.rawValue < $1.key.rawValue }
            for (index, one) in frames.enumerated() {
                #expect(CGRect(x: 80, y: 60, width: 1760, height: 980).insetBy(dx: -0.01, dy: -0.01).contains(one.value), "\(one) in \(names)")
                #expect(!fixed.contains { $0.intersects(one.value) }, "\(one) in \(names)")
                for other in frames[(index + 1)...] { #expect(!one.value.insetBy(dx: 0.01, dy: 0.01).intersects(other.value), "\(one) and \(other) in \(names)") }
                switch one.key.area {
                case .numbers: #expect(plan.numbers.insetBy(dx: -0.01, dy: -HomePlan.line).contains(one.value), "\(one) in \(names)")
                case .blocks where one.key != .agents: #expect(plan.blocks.insetBy(dx: -0.01, dy: 0).contains(one.value), "\(one) in \(names)")
                default: break
                }
            }
            // The chosen order is the order on the screen.
            let numbers = layout.shown(in: .numbers).map { plan.frames[$0]! }, blocks = layout.shown(in: .blocks).map { plan.frames[$0]!.minX }
            #expect(zip(numbers, numbers.dropFirst()).allSatisfy { $0.minX < $1.minX || $0.maxY <= $1.minY }, "\(names)")
            #expect(blocks == blocks.sorted(), "\(names)")
        }
    }
}
