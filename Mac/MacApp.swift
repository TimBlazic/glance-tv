import Core
import ServiceManagement
import SwiftUI

@main
struct MacApp: App {
    @State private var dashboard: Dashboard

    init() {
        #if DEBUG
        let dashboard = Demo.dashboard ?? .standard
        if let page = UserDefaults.standard.string(forKey: "page").flatMap(Dashboard.Page.init) { dashboard.page = page }
        #else
        let dashboard = Dashboard.standard
        #endif
        dashboard.start()
        _dashboard = State(initialValue: dashboard)
    }

    var body: some Scene {
        MenuBarExtra {
            SendView(dashboard: dashboard)
        } label: {
            (dashboard.share.isSharing ? Image(systemName: "tv.badge.wifi.fill") : Image(dashboard.session.isConnected ? "Eye" : "EyeAway"))
                .accessibilityLabel(Bundle.main.appName)
        }
        .menuBarExtraStyle(.window)

        Window(Bundle.main.appName, id: "setup") {
            SetupView(dashboard: dashboard)
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .defaultLaunchBehavior(dashboard.session.isPaired ? .suppressed : .presented)
        .restorationBehavior(.disabled)
    }
}

private extension Dashboard {
    static var standard: Dashboard {
        let id = Bundle.main.bundleIdentifier!
        return Dashboard(folder: URL.applicationSupportDirectory.appending(path: id), keychain: Keychain(service: id))
    }
}

struct MoreMenu: View {
    let dashboard: Dashboard
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Menu {
            Button(dashboard.isRefreshing ? "Refreshing" : "Refresh Now") { Task { await dashboard.refresh(.all) } }.disabled(dashboard.isRefreshing)
            Divider()
            Button("What the TV Shows…") { open(.sources) }
            Button("Customize Home…") { open(.home) }
            Button("Vision Board…") { open(.goals) }
            Button("Name and Background…") { open(.look) }
            Button("Links from iPhone…") { open(.phone) }
            Divider()
            if dashboard.session.isPaired { Button("Forget this Apple TV") { dashboard.session.forget() } }
            // The TV may have started over without this Mac knowing.
            if !dashboard.session.isConnected { Button("Pair with an Apple TV…") { open(.code) } }
            Toggle("Open at Login", isOn: $opensAtLogin)
            Divider()
            Button("Quit \(Bundle.main.appName)") { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            Image(systemName: "gearshape.fill").font(.system(size: 17))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Settings")
        .onChange(of: opensAtLogin) { _, isOn in
            do {
                if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                opensAtLogin = SMAppService.mainApp.status == .enabled
            }
        }
    }

    private func open(_ page: Dashboard.Page) {
        dashboard.page = page
        openWindow(id: "setup")
        NSApp.activate()
    }
}
