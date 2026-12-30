import Core
import SwiftUI

struct SetupView: View {
    @Bindable var dashboard: Dashboard

    var body: some View {
        Group {
            switch dashboard.page {
            case .sources: SourcesPage(dashboard: dashboard)
            case .limits: LimitsPage(dashboard: dashboard)
            case .calendars: CalendarsPage(dashboard: dashboard)
            case .stripe: StripePage(dashboard: dashboard)
            case .x: XPage(dashboard: dashboard)
            case .weather: WeatherPage(dashboard: dashboard)
            case .code: CodePage(dashboard: dashboard)
            case .goals: GoalsPage(dashboard: dashboard)
            case .look: LookPage(dashboard: dashboard)
            case .phone: PhonePage(dashboard: dashboard)
            case .home: HomePage(dashboard: dashboard)
            }
        }
        .frame(width: 744, height: 684)
        .background(Color.panel)
        .foregroundStyle(Color.paper)
        .font(.text(16))
        .tint(.blue)
        .preferredColorScheme(.dark)
        .ignoresSafeArea()
        // The window is taller than the page by its hidden title bar.
        .containerBackground(Color.panel, for: .window)
    }
}

private struct CodePage: View {
    let dashboard: Dashboard
    @State private var digits = ""
    @State private var chosen: FoundTV.ID?
    @FocusState private var isTyping: Bool

    private var session: MacSession { dashboard.session }

    var body: some View {
        Page(number: 2, title: "YOUR TV", text: "Type the code you see on the TV.") {
            HStack(spacing: 12) {
                ForEach(0..<PairingCode.length, id: \.self) { index in
                    box(index).padding(.leading, index == PairingCode.length / 2 ? 17 : 0)
                }
            }
            .background {
                TextField("Code", text: $digits)
                    .textFieldStyle(.plain)
                    .focused($isTyping)
                    .opacity(0.01)
                    .onSubmit(connect)
                    .onChange(of: digits) { digits = String(digits.filter { "0"..."9" ~= $0 }.prefix(PairingCode.length)) }
            }
            .contentShape(.rect)
            .onTapGesture { isTyping = true }
            .onAppear { isTyping = true }
            .padding(.top, 40)

            if session.waitingTVs.count > 1 {
                Picker("Apple TV", selection: $chosen) {
                    ForEach(session.waitingTVs) { Text($0.name).tag($0.id as FoundTV.ID?) }
                }
                .fixedSize()
                .padding(.top, 16)
                .onAppear { chosen = chosen ?? session.waitingTVs.first?.id }
            }
            Text(message).opacity(0.64).padding(.top, 24)
        } footer: {
            Button("Back") { dashboard.page = .sources }.buttonStyle(Pill())
            Spacer()
            Button(session.isPairing ? "Connecting" : "Connect", action: connect)
                .buttonStyle(Pill(isMain: true))
                .disabled(digits.count < PairingCode.length || session.isPairing)
                .keyboardShortcut(.defaultAction)
        }
        .onChange(of: session.isConnected) { if session.isConnected { dashboard.page = .goals } }
    }

    private func box(_ index: Int) -> some View {
        let typed = Array(digits)
        return RoundedRectangle(cornerRadius: 10)
            .fill(Color.raised)
            .strokeBorder(Color.paper, lineWidth: isTyping && index == typed.count ? 2.5 : 0)
            .frame(width: 82, height: 106)
            .overlay { if index < typed.count { PixelText(String(typed[index]), size: 90) } }
    }

    private var message: String {
        switch session.problem {
        case .wrongCode: "That was not the code. The TV shows a new one now."
        case .usedCode: "You already tried that code. Type the new one from the TV."
        case .noTV: "No Apple TV found. Check that the app is open there and that both are on the same Wi-Fi."
        case .noConnection: "The connection was lost. Try the code on the TV once more."
        case .keychain: "The key could not be saved to your Keychain. Try again."
        case nil: "No code? Open \(Bundle.main.appName) on your Apple TV and check that it is on the same Wi-Fi."
        }
    }

    private func connect() {
        guard let code = PairingCode(digits) else { return }
        Task {
            await session.pair(with: session.waitingTVs.first { $0.id == chosen }, code: code)
            digits = ""
        }
    }
}

private struct GoalsPage: View {
    @Bindable var dashboard: Dashboard
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        Page(number: 3, title: "THIS YEAR", text: "Drop in pictures. Add a title or a note if you like.") {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(156), spacing: 14, alignment: .top), count: 4), alignment: .leading, spacing: 18) {
                    ForEach($dashboard.goals) { $goal in
                        GoalCell(goal: $goal, snapshot: dashboard.snapshot, url: dashboard.url(goal.picture)) { dashboard.removeGoal(goal.id) }
                    }
                    if dashboard.goals.count < Dashboard.mostGoals {
                        PictureWell { data in Task { await dashboard.addGoal(data) } } label: {
                            Text("Add a picture")
                                .frame(width: 156, height: 114)
                                .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Color.paper.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])) }
                        }
                    }
                }
            }
            .scrollIndicators(.never)
            .padding(.top, 24)
        } footer: {
            if dashboard.goals.isEmpty {
                Button("Do this later") { dismissWindow(id: "setup") }.buttonStyle(Pill())
            } else {
                let year = Calendar.current.component(.year, from: .now)
                Picker("Year", selection: $dashboard.visionYear) {
                    ForEach(Set([dashboard.visionYear, year, year + 1]).sorted(), id: \.self) { Text(String($0)) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            Spacer()
            Button(dashboard.session.isConnected ? "Show it on the TV" : "Done") { dismissWindow(id: "setup") }
                .buttonStyle(Pill(isMain: true))
                .disabled(dashboard.goals.isEmpty)
                .keyboardShortcut(.defaultAction)
        }
    }
}

private struct GoalCell: View {
    @Binding var goal: Vision.Goal
    let snapshot: Snapshot
    let url: URL?
    let remove: () -> Void
    @State private var isCounting = false
    @State private var isHovered = false

    /// With its number, which only the snapshot has.
    private var live: LiveGoal? { goal.live.map { live in snapshot.vision.value?.goals.first { $0.id == goal.id }?.live ?? live } }

    private var progress: String {
        if let live { return live.progress }
        return goal.total == 0 ? "Track progress" : "\(goal.done) of \(goal.total)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picture(url: url, size: CGSize(width: 156, height: 114))
                .overlay(alignment: .topTrailing) {
                    Button("Remove", systemImage: "xmark.circle.fill", action: remove)
                        .labelStyle(.iconOnly).buttonStyle(.plain).font(.system(size: 18)).padding(6)
                        .opacity(isHovered ? 1 : 0)
                }
                .onHover { isHovered = $0 }
            SmallField(label: "Add a title", text: $goal.title).padding(.top, 2)
            SmallField(label: "Add a note", text: $goal.note)
            Button(progress) { isCounting = true }
                .buttonStyle(Pill(height: 30))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.top, 2)
                .popover(isPresented: $isCounting) { GoalProgress(goal: $goal, snapshot: snapshot) }
        }
        .font(.text(14))
        .frame(width: 156)
    }
}

private struct LookPage: View {
    @Bindable var dashboard: Dashboard
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        Page(title: "WELCOME", text: "How the TV greets you, and a background of your own.") {
            HStack(alignment: .top, spacing: 26) {
                PictureWell { data in Task { await dashboard.setBackground(data) } } label: {
                    if let url = dashboard.url(dashboard.choices.background) {
                        Picture(url: url, size: CGSize(width: 384, height: 216), radius: 10)
                    } else {
                        Text("Add a picture")
                            .frame(width: 384, height: 216)
                            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.paper.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])) }
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("Your first name").opacity(0.64)
                    Field(label: "First name", text: $dashboard.firstName)
                    Spacer()
                    if dashboard.choices.background != nil {
                        Button("Remove the picture") { dashboard.removeBackground() }.buttonStyle(Pill(height: 34))
                    }
                }
                .frame(height: 216)
            }
            .padding(.top, 26)
        } footer: {
            Spacer()
            Button("Done") { dismissWindow(id: "setup") }.buttonStyle(Pill(isMain: true)).keyboardShortcut(.defaultAction)
        }
    }
}
