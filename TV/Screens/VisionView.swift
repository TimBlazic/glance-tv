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
                // Fewer pictures grow, so that no place on the board stays empty.
                card(large, CGSize(width: others.isEmpty ? 1_374 : 800, height: 960), isLarge: true).placed(x: 80, y: 60 + Self.homeSpace)
                ForEach(Array(others.enumerated()), id: \.element.id) { index, goal in
                    if index == 0 {
                        card(goal, CGSize(width: 560, height: others.count == 1 ? 960 : 473)).placed(x: 894, y: 60)
                    } else {
                        let width = (946 - 14 * CGFloat(others.count - 2)) / CGFloat(others.count - 1)
                        card(goal, CGSize(width: width, height: 473)).placed(x: 894 + CGFloat(index - 1) * (width + 14), y: 547)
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
        .frame(width: 372, height: 1...2 ~= count ? 960 : 473, alignment: .topLeading)
        .background(Color.blue, in: .rect(cornerRadius: 16))
    }

    private func card(_ goal: Vision.Goal, _ size: CGSize, isLarge: Bool = false) -> some View {
        let title = goal.title.trimmingCharacters(in: .whitespacesAndNewlines), note = goal.note.trimmingCharacters(in: .whitespacesAndNewlines)
        let showsSteps = isLarge && goal.total > 0, texts = [title, note].filter { !$0.isEmpty }
        return Button { chosen = goal.id } label: {
            ZStack(alignment: .bottomLeading) {
                Backdrop(url: pictureURL.url(goal.picture), side: 1200).frame(width: size.width, height: size.height)
                if !texts.isEmpty || showsSteps {
                    LinearGradient(stops: [.init(color: .ink.opacity(0), location: 0.4), .init(color: .ink.opacity(0.7), location: 0.78), .init(color: .ink.opacity(0.92), location: 1)], startPoint: .top, endPoint: .bottom)
                }
                VStack(alignment: .leading, spacing: 0) {
                    if !title.isEmpty {
                        if isLarge { PixelText(title.uppercased(), size: 170, glows: true) } else { Text(title).font(.text(31, .medium)).lineLimit(2) }
                    }
                    if !note.isEmpty {
                        Text(note).font(.text(isLarge ? 31 : 27)).lineLimit(isLarge ? nil : 2).padding(.top, isLarge && !title.isEmpty ? 28 : 0)
                    }
                    if showsSteps {
                        HStack { Text("Progress"); Spacer(); Text("\(goal.done) of \(goal.total)") }.padding(.top, texts.isEmpty ? 0 : 26)
                        Segments(filled: goal.done, count: goal.total).padding(.top, 9)
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(isLarge ? 38 : 28)
            }
            .frame(width: size.width, height: size.height)
        }
        .accessibilityLabel(texts.isEmpty ? "Picture" : texts.joined(separator: ", "))
        .buttonStyle(CardButtonStyle(scale: 1, reachAbove: isLarge ? Self.homeSpace : 0))
        .focused($focused, equals: goal.id)
        .zIndex(focused == goal.id ? 1 : 0)
    }
}
