import Core
import SwiftUI

struct AgentsView: View {
    let source: Source<Agents>
    let now: Date
    var start: Agents.Question.ID?
    let open: (Agents.Question) -> Void
    @FocusState private var focused: String?

    var body: some View {
        ZStack(alignment: .topLeading) {
            PhotoHeader(landscape: .atacama, top: 210, height: 482)
            PixelText("AGENTS", size: 130, glows: true).placed(x: 292, y: 64)
            Clock(now: now, note: source.note(now: now, freshFor: 600))

            if let agents = source.value {
                Text("Waiting for you").placed(x: 80, y: 216)
                questions(agents.questions)
                rows(agents)
            } else {
                Message(title: source.problem ?? "Not connected", detail: "Open \(Bundle.main.appName) on your Mac to connect your agents.").placed(x: 80, y: 276)
            }
            BackButton().placed(x: 80, y: 78)
        }
        .screen()
        .defaultFocus($focused, first, priority: .userInitiated)
        .task { focused = first }
    }

    private var first: Agents.Question.ID? {
        let questions = source.value?.questions ?? []
        return (questions.first { $0.id == start } ?? questions.first)?.id
    }

    @ViewBuilder private func questions(_ questions: [Agents.Question]) -> some View {
        if questions.isEmpty {
            Message(title: "Nobody needs you", detail: "You will see it here when an agent asks something.").placed(x: 80, y: 276)
        } else {
            ScrollView {
                LazyVStack(spacing: 36) {
                    ForEach(Array(questions.enumerated()), id: \.element.id) { index, question in
                        Button { open(question) } label: { card(question, index.isMultiple(of: 2) ? .paper : .peach) }
                            .buttonStyle(CardButtonStyle())
                            .focused($focused, equals: question.id)
                    }
                }
                .padding(EdgeInsets(top: 20, leading: 30, bottom: 60, trailing: 30))
            }
            .scrollIndicators(.hidden)
            .frame(width: 980, height: 824)
            .focusSection()
            .placed(x: 50, y: 256)
        }
    }

    private func card(_ question: Agents.Question, _ color: Color) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text(question.project)
                Spacer()
                Text("\(question.tool), \(question.age(now: now))").opacity(0.64)
            }
            .lineLimit(1)
            Spacer()
            Text(question.text).font(.text(54, .medium)).tracking(-1.6).lineLimit(3).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
        }
        .padding(EdgeInsets(top: 34, leading: 38, bottom: 34, trailing: 38))
        .frame(width: 920, height: 344)
        .background(color)
        .foregroundStyle(Color.ink)
    }

    private func rows(_ agents: Agents) -> some View {
        let running = agents.running.prefix(4), finished = agents.finished.prefix(6 - running.count)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Working now").padding(.bottom, 9)
            ForEach(running) { row($0, $0.time.length(now: now)) }
            if running.isEmpty { Text("Nothing is running").opacity(0.64).padding(.vertical, 15) }
            if !finished.isEmpty {
                Text("Finished today").padding(.top, 44)
                ForEach(finished) { row($0, $0.time.clock) }
            }
        }
        .placed(x: 1080, y: 216, width: 760)
    }

    private func row(_ job: Agents.Job, _ time: String) -> some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 0) {
                Text(job.project).font(.text(27, .medium))
                Text(job.text).opacity(0.64)
            }
            Spacer()
            Text(time).fixedSize().opacity(0.64)
        }
        .lineLimit(1)
        .padding(.vertical, 15)
        .overlay(alignment: .bottom) { Color.paper.opacity(0.15).frame(height: 1) }
    }
}

struct AgentView: View {
    let question: Agents.Question?
    let now: Date

    var body: some View {
        ZStack(alignment: .topLeading) {
            Backdrop(.atacama).frame(width: 1920, height: 1080).offset(x: -410).frame(width: 740, height: 1080, alignment: .leading).clipped().placed(x: 1180, y: 0)
            LinearGradient(stops: [
                .init(color: .night.opacity(0.8), location: 0), .init(color: .night.opacity(0.25), location: 0.25),
                .init(color: .ink.opacity(0.6), location: 0.6), .init(color: .ink, location: 1),
            ], startPoint: .top, endPoint: .bottom).placed(x: 1180, y: 0, width: 740, height: 1080)
            Clock(now: now)
            Text("Answer it where the agent is running.").placed(x: 1260, y: 943, width: 580)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 28) {
                    BackButton(label: "Agents", isOnLight: true)
                    if let question {
                        Text(question.project)
                        Spacer()
                        Text("\(question.tool), \(question.isGuess ? "quiet" : "waiting") for \(question.asked.length(now: now))").opacity(0.64)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 30)
                Text(question?.text ?? "This one no longer waits for you").font(.text(72, .medium)).tracking(-2.5).lineLimit(6).minimumScaleFactor(0.5)
                if let context = question?.context { Text(context).font(.text(31)).lineLimit(5).frame(maxWidth: 880, alignment: .leading).padding(.top, 32) }
                Spacer(minLength: 30)
                if let steps = question?.steps, !steps.isEmpty { timeline(steps) }
            }
            .padding(EdgeInsets(top: 46, leading: 80, bottom: 60, trailing: 80))
            .frame(width: 1180, height: 1080, alignment: .topLeading)
            .background(Color.paper)
            .foregroundStyle(Color.ink)
        }
        .screen()
    }

    private func timeline(_ steps: [Agents.Step]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What it did").font(.text(27, .medium)).padding(.bottom, 4)
            ForEach(Array(steps.suffix(4).enumerated()), id: \.offset) { _, step in
                HStack(spacing: 0) {
                    Text(step.time.clock).opacity(0.64).frame(width: 92, alignment: .leading)
                    Text(step.text).lineLimit(1)
                }
            }
        }
    }
}

struct Message: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.text(54, .medium)).tracking(-1.6)
            Text(detail)
        }
        .frame(maxWidth: 920, alignment: .leading)
    }
}
