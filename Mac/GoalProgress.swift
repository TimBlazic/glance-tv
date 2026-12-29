import Core
import SwiftUI

/// Chooses what a goal counts: nothing, steps by hand or a number from a connected source.
struct GoalProgress: View {
    private enum Kind: Hashable { case none, steps, live(LiveGoal.Metric) }

    @Binding var goal: Vision.Goal
    let snapshot: Snapshot

    private var kind: Binding<Kind> {
        Binding {
            goal.live.map { .live($0.metric) } ?? (goal.total > 0 ? .steps : .none)
        } set: { kind in
            switch kind {
            case .none: (goal.live, goal.done, goal.total) = (nil, 0, 0)
            case .steps: (goal.live, goal.total) = (nil, max(goal.total, 5))
            case .live(let metric): goal.live = LiveGoal(metric: metric, target: 0, currency: metric.isMoney ? currencies.first : nil)
            }
        }
    }

    private var currencies: [String] {
        guard let earnings = snapshot.earnings.value else { return [] }
        let all = (earnings.recurring + earnings.periods.flatMap(\.total)).map(\.currency)
        return all.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Count", selection: kind) {
                Text("Nothing").tag(Kind.none)
                Text("Steps by hand").tag(Kind.steps)
                Divider()
                ForEach(LiveGoal.Metric.allCases, id: \.self) { Text($0.name).tag(Kind.live($0)) }
            }
            if let live = goal.live {
                HStack {
                    TextField("Goal", value: Binding { live.target } set: { goal.live?.target = min(max($0, 0), 999_999_999) }, format: .number.locale(.app))
                        .frame(width: 150)
                    if live.metric.isMoney { currency(live) }
                }
                Text(note(live)).opacity(0.64).fixedSize(horizontal: false, vertical: true)
            } else if goal.total > 0 {
                Stepper("Steps: \(goal.total)", value: $goal.total, in: 1...30)
                Stepper("Done: \(goal.done)", value: $goal.done, in: 0...goal.total)
            }
        }
        .onChange(of: goal.total) { goal.done = min(goal.done, goal.total) }
        .font(.text(14))
        .frame(width: 250, alignment: .leading)
        .padding()
    }

    @ViewBuilder private func currency(_ live: LiveGoal) -> some View {
        let all = currencies + [live.currency].compactMap(\.self).filter { !currencies.contains($0) }
        if all.count > 1 {
            Picker("Currency", selection: Binding { live.currency ?? all[0] } set: { goal.live?.currency = $0 }) {
                ForEach(all, id: \.self) { Text($0) }
            }
            .labelsHidden()
        } else if let only = all.first {
            Text(only)
        }
    }

    private func note(_ live: LiveGoal) -> String {
        let hasSource = live.metric == .followers ? snapshot.x.value != nil : snapshot.earnings.value != nil
        guard hasSource else { return "Connect \(live.metric == .followers ? "X" : "Stripe") to fill it in." }
        guard let vision = snapshot.vision.value, let filled = vision.goals.first(where: { $0.id == goal.id })?.live, let now = filled.now else {
            return "Counts from January \(String(snapshot.vision.value?.year ?? 0))."
        }
        return "Now \(filled.text(now)). It updates itself."
    }
}
