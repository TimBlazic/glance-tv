import Core
import SwiftUI

@main
struct MacApp: App {
    @State private var session: MacSession

    init() {
        let session = MacSession(
            keys: Keychain(service: Bundle.main.bundleIdentifier!),
            services: Services(name: Bundle.main.serviceName),
            contents: { _ in nil }
        )
        let firstName = NSFullUserName().split(separator: " ").first.map(String.init)
        session.snapshot = Snapshot(made: .now, firstName: firstName)
        session.start()
        _session = State(initialValue: session)
    }

    var body: some Scene {
        MenuBarExtra {
            Menu(session: session)
        } label: {
            Image(systemName: session.isConnected ? "tv.fill" : "tv")
                .accessibilityLabel(Bundle.main.appName)
        }

        Window(Bundle.main.appName, id: "setup") {
            SetupView(session: session)
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .defaultLaunchBehavior(session.isPaired ? .suppressed : .presented)
        .restorationBehavior(.disabled)
    }
}

private struct Menu: View {
    let session: MacSession
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(session.isConnected ? "Connected to your Apple TV" : session.isPaired ? "Your Apple TV is away" : "No Apple TV yet")
        Divider()
        if session.isPaired {
            Button("Forget this Apple TV") { session.forget() }
        } else {
            Button("Set Up…") {
                openWindow(id: "setup")
                NSApp.activate()
            }
        }
        Button("Quit \(Bundle.main.appName)") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
