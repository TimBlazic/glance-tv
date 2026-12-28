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
                row("Claude limits", "How much of your plan is used", isOn: dashboard.hasLimits, problem: nil) { open(.limits, dashboard.hasLimits) }
                row("Stripe", "MRR and earnings", isOn: dashboard.hasStripe, problem: shown.earnings.problem) { open(.stripe, dashboard.hasStripe) }
                row("Calendar", "This week, from Apple and Google", isOn: dashboard.choices.usesCalendar, problem: shown.calendar.problem) {
                    if dashboard.isCalendarRefused && !dashboard.choices.usesCalendar {
                        Text("Allow it in System Settings, Privacy").opacity(0.64)
                    }
                    toggle(dashboard.choices.usesCalendar) {
                        if dashboard.choices.usesCalendar { dashboard.disconnectCalendar() } else { Task { await dashboard.connectCalendar() } }
                    }
                }
                row("X", "Followers and posts", isOn: dashboard.hasX, problem: shown.x.problem) { open(.x, dashboard.hasX) }
                row("Grok Bot", "Agents and usage", isOn: false, problem: nil) { Text("Not available yet").opacity(0.64) }
            }
            .padding(.top, 14)
        } footer: {
            Text("Your keys stay on this Mac.").opacity(0.64)
            Spacer()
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

struct LimitsPage: View {
    let dashboard: Dashboard
    @State private var problem: String?

    var body: some View {
        Page(title: "CLAUDE LIMITS", text: "Claude Code tells your plan limits only to its status line.") {
            VStack(alignment: .leading, spacing: 14) {
                Text("Connect changes one entry, statusLine, in ~/.claude/settings.json. A small script there keeps a copy of the limits on this Mac and then runs the status line you have now, so it looks the same as before.")
                Text("Disconnect puts back the entry that was there. The numbers show up after the next answer from Claude Code in a terminal.")
                if let problem { Text(problem).foregroundStyle(Color.peach) }
            }
            .padding(.top, 24)
        } footer: {
            Button("Back") { dashboard.page = .sources }.buttonStyle(Pill())
            Spacer()
            Button(dashboard.hasLimits ? "Disconnect" : "Connect") {
                do {
                    if dashboard.hasLimits { try dashboard.disconnectLimits() } else { try dashboard.connectLimits() }
                    dashboard.page = .sources
                } catch {
                    problem = "The settings of Claude Code could not be read, so nothing was changed."
                }
            }
            .buttonStyle(Pill(isMain: true))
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
            VStack(alignment: .leading, spacing: 14) {
                Text("In Stripe, create a restricted key and set these three to Read: Balance transaction sources, Subscriptions and Coupons. Leave everything else on None.")
                Link("Open API keys in Stripe", destination: URL(string: "https://dashboard.stripe.com/apikeys")!).underline()
                Field(label: "rk_live_…", text: $key, isSecret: true).padding(.top, 8)
                if let problem { Text(problem).foregroundStyle(Color.peach) }
            }
            .padding(.top, 24)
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

struct XPage: View {
    let dashboard: Dashboard
    @State private var keys = XKeys(consumerKey: "", consumerSecret: "", token: "", tokenSecret: "")
    @State private var problem: String?
    @State private var isBusy = false

    var body: some View {
        Page(title: "X", text: "Paste the keys of your own X developer app.") {
            VStack(alignment: .leading, spacing: 14) {
                Text("X charges you for each day it is asked, so this app asks once a day: for your profile and your 20 latest posts.")
                Link("Open the X developer console", destination: URL(string: "https://console.x.com")!).underline()
                Grid(horizontalSpacing: 14, verticalSpacing: 12) {
                    GridRow {
                        Field(label: "API key", text: $keys.consumerKey, isSecret: true)
                        Field(label: "API key secret", text: $keys.consumerSecret, isSecret: true)
                    }
                    GridRow {
                        Field(label: "Access token", text: $keys.token, isSecret: true)
                        Field(label: "Access token secret", text: $keys.tokenSecret, isSecret: true)
                    }
                }
                .padding(.top, 4)
                if let problem { Text(problem).foregroundStyle(Color.peach) }
            }
            .padding(.top, 20)
        } footer: {
            ConnectFooter(dashboard: dashboard, isConnected: dashboard.hasX, isBusy: isBusy) {
                dashboard.disconnectX()
                dashboard.page = .sources
            } connect: {
                func trim(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
                Task {
                    isBusy = true
                    problem = await dashboard.connectX(XKeys(
                        consumerKey: trim(keys.consumerKey), consumerSecret: trim(keys.consumerSecret), token: trim(keys.token), tokenSecret: trim(keys.tokenSecret)
                    ))
                    isBusy = false
                    if problem == nil { dashboard.page = .sources }
                }
            }
        }
    }
}
