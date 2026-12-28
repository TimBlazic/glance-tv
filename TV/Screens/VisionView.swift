import Core
import SwiftUI

struct VisionView: View {
    let source: Source<Vision>
    let now: Date
    @State private var chosen: Vision.Goal.ID?
    @FocusState private var focused: Vision.Goal.ID?
    @Environment(\.pictureURL) private var pictureURL
    /// The large card takes focus only below the Home button, so that up leads to it.
    private static let homeSpace: CGFloat = 110

    var body: some View {
        let goals = Array((source.value?.goals ?? []).prefix(5))
        let large = goals.first { $0.id == chosen } ?? goals.first
        let others = goals.filter { $0.id != large?.id }
        ZStack(alignment: .topLeading) {
            if let large {
                card(large, CGSize(width: 800, height: 960), isLarge: true).placed(x: 80, y: 60 + Self.homeSpace)
                ForEach(Array(others.enumerated()), id: \.element.id) { index, goal in
                    if index == 0 {
                        card(goal, CGSize(width: 560, height: 473)).placed(x: 894, y: 60)
                    } else {
                        card(goal, CGSize(width: 306, height: 473)).placed(x: 894 + CGFloat(index - 1) * 320, y: 547)
                    }
                }
            } else {
                Message(
                    title: source.value == nil ? source.problem ?? "Nothing here yet" : "No pictures yet",
                    detail: "Open \(Bundle.main.appName) on your Mac and add what matters to you this year."
                ).placed(x: 80, y: 190)
            }
            year(source.value?.year ?? Calendar.current.component(.year, from: now), goals.count).placed(x: 1468, y: 60)
            BackButton().background(Color.ink.opacity(0.5), in: .capsule)
                .placed(x: large == nil ? 80 : 110, y: large == nil ? 78 : 90)
                .zIndex(2)
        }
        .screen()
        .defaultFocus($focused, goals.first?.id, priority: .userInitiated)
    }

    private func year(_ year: Int, _ count: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { Text("Vision board"); Spacer(); Text(now.clock) }
            Spacer()
            PixelText(String(year), size: 120)
            if count > 0 { Text(count == 1 ? "One thing\nthat matters this year" : "\(count.spelledOut) things\nthat matter this year").padding(.top, 26) }
        }
        .padding(EdgeInsets(top: 34, leading: 38, bottom: 34, trailing: 38))
        .frame(width: 372, height: 473, alignment: .topLeading)
        .background(Color.blue, in: .rect(cornerRadius: 16))
    }

    private func card(_ goal: Vision.Goal, _ size: CGSize, isLarge: Bool = false) -> some View {
        Button { chosen = goal.id } label: {
            ZStack(alignment: .bottomLeading) {
                Backdrop(url: pictureURL.url(goal.picture), side: 1200).frame(width: size.width, height: size.height)
                LinearGradient(colors: [.ink.opacity(0), .ink.opacity(0.92)], startPoint: UnitPoint(x: 0, y: 0.4), endPoint: .bottom)
                VStack(alignment: .leading, spacing: 0) {
                    if isLarge {
                        PixelText(goal.title.uppercased(), size: 170, glows: true)
                        if !goal.note.isEmpty { Text(goal.note).font(.text(31)).padding(.top, 28) }
                        if goal.total > 0 {
                            HStack { Text("Progress"); Spacer(); Text("\(goal.done) of \(goal.total)") }.padding(.top, 26)
                            Segments(filled: goal.done, count: goal.total).padding(.top, 9)
                        }
                    } else {
                        Text(goal.title).font(.text(31, .medium)).lineLimit(2)
                        if !goal.note.isEmpty { Text(goal.note).lineLimit(2) }
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(isLarge ? 38 : 28)
            }
            .frame(width: size.width, height: size.height)
        }
        .buttonStyle(CardButtonStyle(scale: 1, reachAbove: isLarge ? Self.homeSpace : 0))
        .focused($focused, equals: goal.id)
        .zIndex(focused == goal.id ? 1 : 0)
    }
}
