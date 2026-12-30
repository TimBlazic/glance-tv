import Core
import Feeds
import SwiftUI

struct SourcesPage: View {
    let dashboard: Dashboard
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        let shown = dashboard.snapshot
        Page(number: dashboard.session.isPaired ? nil : 1, title: "CONNECT", text: "Pick what you want to see on the TV.") {
            VStack(spacing: 0) {
                row("Claude Code", "Your agents and what they work on", isOn: dashboard.choices.usesClaude, problem: shown.agents.problem) {
                    if dashboard.hasClaudeCode || dashboard.choices.usesClaude {
                        toggle(dashboard.choices.usesClaude) { Task { await dashboard.setClaude(!dashboard.choices.usesClaude) } }
                    } else {
                        Text("Not found on this Mac").opacity(0.64)
                    }
                }
                row(
                    "Claude limits", dashboard.isWaitingForLimits && dashboard.needsClaudeSignIn ? "Click Change to see what is missing" : "How much of your plan is used",
                    isOn: dashboard.hasLimits, problem: dashboard.isWaitingForLimits ? "Waiting for data" : nil
                ) { open(.limits, dashboard.hasLimits) }
                row("Stripe", "MRR and earnings", isOn: dashboard.hasStripe, problem: shown.earnings.problem) { open(.stripe, dashboard.hasStripe) }
                row("Calendar", "This week, from Apple and Google", isOn: dashboard.choices.usesCalendar, problem: shown.calendar.problem) {
                    if dashboard.isCalendarRefused && !dashboard.choices.usesCalendar {
                        Text("Allow it in System Settings, Privacy").opacity(0.64)
                    }
                    if dashboard.choices.usesCalendar { open(.calendars, true) } else { toggle(false) { Task { await dashboard.connectCalendar() } } }
                }
                row("X", "Followers and posts", isOn: dashboard.hasX, problem: shown.x.problem) { open(.x, dashboard.hasX) }
                row("Grok Bot", "How much of your weekly limit is used", isOn: dashboard.usesGrok, problem: dashboard.grokMeter == nil ? "Not connected, open Grok Bot" : nil) {
                    if dashboard.hasGrokBot || dashboard.usesGrok {
                        toggle(dashboard.usesGrok) { dashboard.setGrok(!dashboard.usesGrok) }
                    } else {
                        Text("Not found on this Mac").opacity(0.64)
                    }
                }
                row("GitHub", "Pull requests that wait for you", isOn: dashboard.usesGitHub, problem: shown.pulls?.problem) {
                    if dashboard.hasGitHubCLI || dashboard.usesGitHub {
                        toggle(dashboard.usesGitHub) { Task { await dashboard.setGitHub(!dashboard.usesGitHub) } }
                    } else {
                        Text("Install the GitHub CLI first").opacity(0.64)
                    }
                }
                row("Weather", "The temperature next to the time", isOn: dashboard.choices.place != nil, problem: dashboard.choices.place?.name) { open(.weather, dashboard.choices.place != nil) }
            }
            .padding(.top, 14)
        } footer: {
            Text("Your keys stay on this Mac.").opacity(0.64)
            Spacer()
            if dashboard.session.isPaired { Button("Customize Home") { dashboard.page = .home }.buttonStyle(Pill()) }
            Button(dashboard.session.isPaired ? "Done" : "Continue") {
                if dashboard.session.isPaired { dismissWindow(id: "setup") } else { dashboard.page = .code }
            }
            .buttonStyle(Pill(isMain: true)).keyboardShortcut(.defaultAction)
        }
    }

    private func row(_ name: String, _ detail: String, isOn: Bool, problem: String?, @ViewBuilder control: () -> some View) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(.text(16, .medium))
                Text(detail).font(.text(14)).opacity(0.64)
            }
            Spacer()
            if isOn { Text(problem ?? "Connected").opacity(0.64) }
            control()
        }
        .lineLimit(1)
        .frame(height: 49)
        .overlay(alignment: .top) { Color.paper.opacity(0.15).frame(height: 1) }
    }

    private func toggle(_ isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(isOn ? "Disconnect" : "Connect", action: action).buttonStyle(Pill(isMain: !isOn, height: 34))
    }

    private func open(_ page: Dashboard.Page, _ isOn: Bool) -> some View {
        Button(isOn ? "Change" : "Connect") { dashboard.page = page }.buttonStyle(Pill(isMain: !isOn, height: 34))
    }
}

private struct ConnectFooter: View {
    let dashboard: Dashboard
    let isConnected: Bool
    var isBusy = false
    let disconnect: () -> Void
    let connect: () -> Void

    var body: some View {
        Button("Back") { dashboard.page = .sources }.buttonStyle(Pill())
        Spacer()
        if isConnected { Button("Disconnect", action: disconnect).buttonStyle(Pill()) }
        Button(isBusy ? "Connecting" : "Connect", action: connect).buttonStyle(Pill(isMain: true)).disabled(isBusy).keyboardShortcut(.defaultAction)
    }
}

private struct Step<Content: View>: View {
    let number: Int
    let content: Content

    init(_ number: Int, @ViewBuilder content: () -> Content) {
        self.number = number
        self.content = content()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)").monospacedDigit().opacity(0.64)
            content.tint(.paper).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct LimitsPage: View {
    let dashboard: Dashboard
    @State private var isBusy = false

    private var status: String {
        if let limits = dashboard.planLimits, !limits.meters.isEmpty { return "Last read \(limits.updated.formatted(.relative(presentation: .named)))." }
        return dashboard.limitsProblem.map { dashboard.needsClaudeSignIn ? "\($0). Do step 1, then click Check again." : "\($0)." } ?? "Waiting for the first numbers."
    }

    var body: some View {
        Page(title: "CLAUDE LIMITS", text: "See how much of your Claude plan is used.") {
            VStack(alignment: .leading, spacing: 9) {
                Step(1) { Text("Open Terminal and run **claude auth login**. The Claude desktop app has a sign-in of its own, so do this once even if you use only the app.").textSelection(.enabled) }
                Step(2) { Text("Click **Connect**. Every 15 minutes this app asks Claude Code for its usage report, which takes nothing from your plan.") }
                if dashboard.hasLimits { Text(status).padding(.top, 6) }
            }
            .padding(.top, 24)
        } footer: {
            Button("Back") { dashboard.page = .sources }.buttonStyle(Pill())
            Spacer()
            if dashboard.hasLimits { Button(isBusy ? "Checking" : "Check again") { change { await dashboard.readLimits(isAsked: true) } }.buttonStyle(Pill()).disabled(isBusy) }
            Button(dashboard.hasLimits ? "Disconnect" : "Connect") { change { await dashboard.setLimits(!dashboard.hasLimits) } }
                .buttonStyle(Pill(isMain: true)).disabled(isBusy)
        }
    }

    private func change(_ work: @escaping () async -> Void) {
        Task {
            isBusy = true
            await work()
            isBusy = false
        }
    }
}

struct WeatherPage: View {
    let dashboard: Dashboard
    @State var name = ""
    @State private var places: [WeatherPlace] = []
    @State private var note: String?

    var body: some View {
        Page(title: "WEATHER", text: "Pick the place whose temperature the TV shows next to the time.") {
            VStack(alignment: .leading, spacing: 0) {
                Field(label: dashboard.choices.place?.name ?? "Town or city", text: $name)
                ForEach(places, id: \.self) { place in
                    Button {
                        Task { await dashboard.setPlace(place) }
                        dashboard.page = .sources
                    } label: {
                        HStack(spacing: 10) {
                            Text(place.name).font(.text(16, .medium))
                            Text(place.region).opacity(0.64)
                            Spacer()
                        }
                        .lineLimit(1)
                        .frame(height: 42)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .overlay(alignment: .bottom) { Color.paper.opacity(0.15).frame(height: 1) }
                }
                .padding(.top, 6)
                if let note { Text(note).opacity(0.64).padding(.top, 16) }
            }
            .padding(.top, 24)
        } footer: {
            Button("Back") { dashboard.page = .sources }.buttonStyle(Pill())
            Text("Weather data by [Open-Meteo.com](https://open-meteo.com)").tint(.paper).opacity(0.64).padding(.leading, 12)
            Spacer()
            if dashboard.choices.place != nil {
                Button("Disconnect") {
                    Task { await dashboard.setPlace(nil) }
                    dashboard.page = .sources
                }
                .buttonStyle(Pill())
            }
        }
        .task(id: name) {
            let name = name.trimmingCharacters(in: .whitespaces)
            guard name.count > 1 else { return (places, note) = ([], nil) }
            // Asks only when the typing stops.
            guard (try? await Task.sleep(for: .milliseconds(400))) != nil else { return }
            do {
                let found = try await dashboard.places(name)
                if !Task.isCancelled { (places, note) = (found, found.isEmpty ? "No place with that name." : nil) }
            } catch {
                if !Task.isCancelled { (places, note) = ([], "The places could not be loaded. Check your internet connection.") }
            }
        }
    }
}

struct CalendarsPage: View {
    let dashboard: Dashboard

    var body: some View {
        Page(title: "CALENDARS", text: "Pick the calendars your TV shows. An event that is in two of them shows up once.") {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(dashboard.calendars.byAccount, id: \.account) { account, calendars in
                        Text(account).opacity(0.64).padding(.top, 14).padding(.bottom, 6)
                        ForEach(calendars) { calendar in
                            Toggle(isOn: Binding(get: { calendar.isOn }, set: { dashboard.setCalendar(calendar.id, isOn: $0) })) {
                                HStack(spacing: 10) {
                                    Circle().fill(Color(rgb: calendar.color)).frame(width: 10, height: 10)
                                    Text(calendar.name).font(.text(16, .medium)).lineLimit(1)
                                    Spacer()
                                }
                            }
                            .toggleStyle(.switch).controlSize(.small)
                            .frame(height: 36)
                            .overlay(alignment: .top) { Color.paper.opacity(0.15).frame(height: 1) }
                        }
                    }
                    if dashboard.calendars.isEmpty { Text("macOS has no calendars yet. Add an account in the Calendar app.").opacity(0.64).padding(.top, 20) }
                }
                .padding(.trailing, 14)
            }
            .padding(.top, 8).padding(.bottom, 16)
        } footer: {
            Button("Back") { dashboard.page = .sources }.buttonStyle(Pill())
            Spacer()
            Button("Disconnect") {
                dashboard.disconnectCalendar()
                dashboard.page = .sources
            }
            .buttonStyle(Pill())
        }
    }
}

struct StripePage: View {
    let dashboard: Dashboard
    @State private var key = ""
    @State private var problem: String?
    @State private var isBusy = false

    var body: some View {
        Page(title: "STRIPE", text: "Paste a restricted key that can only read.") {
            VStack(alignment: .leading, spacing: 9) {
                Step(1) { Text("Open \(Text("[API keys in Stripe](https://dashboard.stripe.com/apikeys)").underline()), click **Create secret key** and choose custom permissions.") }
                Step(2) { Text("Set **Balance transaction sources**, **Subscriptions** and **Coupons** to Read. Leave everything else on None.") }
                Step(3) { Text("Click **Create key** and copy it. Stripe shows it once.") }
                Field(label: "rk_live_…", text: $key, isSecret: true).padding(.top, 8)
                if let problem { Text(problem).foregroundStyle(Color.peach) }
            }
            .padding(.top, 18)
        } footer: {
            ConnectFooter(dashboard: dashboard, isConnected: dashboard.hasStripe, isBusy: isBusy) {
                dashboard.disconnectStripe()
                dashboard.page = .sources
            } connect: {
                Task {
                    isBusy = true
                    problem = await dashboard.connectStripe(key)
                    isBusy = false
                    if problem == nil { dashboard.page = .sources }
                }
            }
        }
    }
}

private extension XSpending {
    var text: String {
        // Rounded up to a cent, so that it never shows less than it was.
        let used = ((dollars * 1_000).rounded() / 10).rounded(.up) / 100
        guard isUsedUp else { return "About $\(used.formatted(.number.precision(.fractionLength(2)).locale(Locale(identifier: "en_GB")))) of $\(Self.limit) used this month." }
        let day = startsOver.formatted(Date.FormatStyle(locale: Locale(identifier: "en_GB"), timeZone: .gmt).day().month(.wide))
        return "This month's $\(Self.limit) is used up. Posts wait until \(day), only your followers are still read."
    }
}

struct XPage: View {
    let dashboard: Dashboard
    @State private var name = ""
    @State private var token = ""
    @State private var problem: String?
    @State private var isBusy = false

    var body: some View {
        Page(title: "X", text: "You need your username and one token.") {
            VStack(alignment: .leading, spacing: 9) {
                Step(1) { Text("Open \(Text("[console.x.com](https://console.x.com)").underline()) and choose your app, or make one with New App.") }
                Step(2) { Text("In **Keys and tokens**, generate the **Bearer Token** and copy it. X shows it once, and a new one replaces the old one.") }
                Step(3) { Text("Buy credits in the console. This app reads your profile and new posts once a day and stops at $\(XSpending.limit) a month.") }
                HStack(spacing: 14) {
                    Field(label: "Username", text: $name).frame(width: 210)
                    Field(label: "Bearer Token", text: $token, isSecret: true)
                }
                .padding(.top, 8)
                if let problem {
                    Text(problem).foregroundStyle(Color.peach)
                } else if let spending = dashboard.xSpending {
                    Text(spending.text).foregroundStyle(spending.isUsedUp ? Color.peach : .paper.opacity(0.64)).padding(.top, 2)
                }
            }
            .padding(.top, 18)
        } footer: {
            ConnectFooter(dashboard: dashboard, isConnected: dashboard.hasX, isBusy: isBusy) {
                dashboard.disconnectX()
                dashboard.page = .sources
            } connect: {
                Task {
                    isBusy = true
                    problem = await dashboard.connectX(name: name, token: token)
                    isBusy = false
                    if problem == nil { dashboard.page = .sources }
                }
            }
        }
    }
}
