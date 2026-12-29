import Core
import SwiftUI

@main
struct TVApp: App {
    @State private var session = TVSession(
        keys: Keychain(service: Bundle.main.bundleIdentifier!),
        services: Services(name: Bundle.main.serviceName)
    )
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(Background.key) private var background = Background.standard

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG && targetEnvironment(simulator)
                if isDemo { DemoHome() } else { content }
                #else
                content
                #endif
            }
            .ignoresSafeArea()
            .preferredColorScheme(.dark)
            .onChange(of: session.snapshot?.ownBackground) { _, new in if new != nil { background = .own } }
        }
        .onChange(of: scenePhase, initial: true) {
            #if DEBUG && targetEnvironment(simulator)
            if isDemo { return }
            #endif
            if scenePhase == .active { session.start() } else if scenePhase == .background { session.stop() }
        }
    }

    #if DEBUG && targetEnvironment(simulator)
    private var isDemo: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }
    #endif

    @ViewBuilder private var content: some View {
        switch session.phase {
        case .code(let code, let expires):
            CodeView(code: code.text, expires: expires)
        case .joining:
            CodeView(code: nil, expires: nil)
        case .home where session.isNew:
            ConnectedView { session.isNew = false }
        case .home:
            HomeView(
                snapshot: session.snapshot, pairAgain: session.isConnected ? nil : { session.pairAgain() },
                opening: session.opening, opened: { session.opened($0) }
            )
            .newsBanner(session.video == nil ? session.news.first : nil) { session.dismiss($0) }
            .onChange(of: session.news.first?.id) { if !session.news.isEmpty { Chime.shared.play() } }
            .environment(\.status, status)
            .environment(\.calendarSwitch, CalendarSwitch(isAway: !session.isConnected) { session.setCalendar($0, isOn: $1) })
            .environment(\.refresh, Refreshing(isRunning: session.isRefreshing, result: session.refreshResult) { session.refresh($0) })
            .fullScreenCover(item: Binding(get: { session.video }, set: { if $0 == nil { session.stopVideo() } })) { video in
                SharedWindowView(video: video) { session.stopVideo() }
                    .newsBanner(session.news.first) { session.dismiss($0) }
                    .ignoresSafeArea()
            }
            .environment(\.pictureURL, PictureLookup(received: session.picturesReceived, url: { [pictures = session.pictures] in pictures.url(for: $0) }))
        }
    }

    private var status: String? {
        if session.isConnected { return nil }
        guard let made = session.snapshot?.made else { return "Waiting for your Mac" }
        let time = Calendar.current.isDateInToday(made) ? made.clock : "\(made.dayName) \(made.clock)"
        return "Your Mac is away, last update \(time)"
    }
}
