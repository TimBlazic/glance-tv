#if DEBUG
import AppKit
import Core
import Feeds
import SwiftUI

/// For trying the app without real accounts: -demo <folder> keeps everything in that folder and reads agents from its "claude" folder.
/// -pages <folder> saves a picture of every page, with goals made from the pictures in -pictures <folder>, -commands <file> runs the lines written to that file.
@MainActor enum Demo {
    static var dashboard: Dashboard? {
        let defaults = UserDefaults.standard
        guard let path = defaults.string(forKey: "demo") else { return nil }
        let folder = URL(filePath: path)
        let dashboard = Dashboard(
            folder: folder, keychain: Keychain(service: Bundle.main.bundleIdentifier! + ".demo"),
            claude: ClaudeFeed(folder: folder.appending(path: "claude"))
        )
        dashboard.firstName = "Demo"
        if let pages = defaults.string(forKey: "pages") { Task { await draw(dashboard, to: URL(filePath: pages)) } }
        if let commands = defaults.string(forKey: "commands") { Task { await follow(URL(filePath: commands), dashboard) } }
        return dashboard
    }

    private static func follow(_ file: URL, _ dashboard: Dashboard) async {
        var done = 0
        while true {
            let lines = ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
            for line in lines.dropFirst(done) {
                done += 1
                let parts = line.split(separator: " ", maxSplits: 1).map(String.init), rest = parts.dropFirst().first ?? ""
                switch parts[0] {
                case "pair":
                    if let code = PairingCode(rest) { await dashboard.session.pair(code: code) }
                    print("pair:", dashboard.session.isPaired, dashboard.session.problem.map { "\($0)" } ?? "no problem")
                case "forget": dashboard.session.forget()
                case "claude": await dashboard.setClaude(rest == "on")
                case "limits": await dashboard.setLimits(rest != "off")
                case "goal":
                    if let data = try? Data(contentsOf: URL(filePath: rest)) { await dashboard.addGoal(data) }
                    if let last = dashboard.goals.indices.last { dashboard.goals[last].title = "Goal \(last + 1)" }
                // The parts to show, in order. The rest is off.
                case "home":
                    let on = rest.split(separator: ",").compactMap { HomePart(rawValue: String($0)) }
                    dashboard.home = HomeLayout(items: on.map { .init($0) } + HomePart.allCases.filter { !on.contains($0) }.map { .init($0, isOn: false) })
                case "parts":
                    print("parts:", dashboard.home.shown.map(\.rawValue), "goals", dashboard.goals.count, "sent", dashboard.session.snapshot?.vision.value?.goals.count ?? 0)
                case "background": if let data = try? Data(contentsOf: URL(filePath: rest)) { await dashboard.setBackground(data) }
                case "folder": dashboard.setLinkFolder(URL(filePath: rest)); print("folder:", dashboard.linkFolderProblem ?? "set")
                case "sent": print("sent:", dashboard.choices.sent.map { "\($0.target.id) from \($0.sender)" })
                case "send": print("send:", await dashboard.send(rest, plays: true) ?? "shown")
                case "status": print("status: paired", dashboard.session.isPaired, "connected", dashboard.session.isConnected, "waiting", dashboard.session.waitingTVs.count)
                default: print("unknown", line)
                }
                fflush(stdout)
            }
            try? await Task.sleep(for: .milliseconds(300))
        }
    }

    private static func draw(_ dashboard: Dashboard, to folder: URL) async {
        try? await Task.sleep(for: .seconds(1))
        let pages: [(String, Dashboard.Page)] = [("sources", .sources), ("limits", .limits), ("calendars", .calendars), ("stripe", .stripe), ("x", .x), ("code", .code), ("goals", .goals), ("look", .look), ("phone", .phone)]
        dashboard.calendars = ["iCloud", "someone@example.com", "Work"].enumerated().flatMap { index, account in
            ["Family", "Home", "Trips"].map { SharedCalendar(id: account + $0, name: $0, account: account, color: 0x465CD6 << index, isOn: $0 != "Trips") }
        }
        dashboard.xSpending = XSpending(dollars: 0.12, startsOver: .now)
        for (name, page) in pages {
            dashboard.page = page
            await picture(SetupView(dashboard: dashboard), folder.appending(path: "mac-\(name).png"))
        }
        let weather = WeatherPage(dashboard: dashboard, name: "Vienna").frame(width: 744, height: 684).background(Color.panel).foregroundStyle(Color.paper).font(.text(16))
        await picture(weather, folder.appending(path: "mac-weather.png"), after: .seconds(4))
        dashboard.page = .x
        dashboard.xSpending = XSpending(dollars: 1.98, isUsedUp: true, startsOver: Date(timeIntervalSince1970: 1_801_440_000))
        await picture(SetupView(dashboard: dashboard), folder.appending(path: "mac-x-limit.png"))
        dashboard.page = .home
        dashboard.change {
            let start = Calendar.current.dateInterval(of: .month, for: .now)!.start
            $0.earnings = .connected(updated: .now, Earnings(
                periods: [.init(kind: .month, start: start, total: [Money(minorUnits: 421_000, currency: "EUR")], before: [], bars: [])],
                recurring: [Money(minorUnits: 186_000, currency: "EUR")], subscribers: 62, latest: []
            ))
            $0.x = .connected(updated: .now, XStats(name: "Demo", handle: "demo", followers: 2_431, month: .init(start: start, views: 104_380, posts: 9, updated: .now)))
        }
        await picture(SetupView(dashboard: dashboard), folder.appending(path: "mac-home.png"))
        await drawGoals(dashboard, to: folder)
        dashboard.page = .home
        // The same page with fewer parts in another order, and with none.
        dashboard.home.move(.agents, to: 2)
        dashboard.home.set(.earned, isOn: false)
        dashboard.home.set(.vision, isOn: false)
        await picture(SetupView(dashboard: dashboard), folder.appending(path: "mac-home-chosen.png"))
        for part in HomePart.allCases { dashboard.home.set(part, isOn: false) }
        await picture(SetupView(dashboard: dashboard), folder.appending(path: "mac-home-none.png"))
        dashboard.home = .standard
        await picture(SendView(dashboard: dashboard), folder.appending(path: "mac-send.png"))
        print("pages: done")
        fflush(stdout)
    }

    private static func drawGoals(_ dashboard: Dashboard, to folder: URL) async {
        guard let path = UserDefaults.standard.string(forKey: "pictures") else { return }
        dashboard.goals = []
        let goals: [(String, String, String, LiveGoal?)] = [
            ("demo-general", "Summit", "On the top by August", nil), ("demo-fortuna", "Two weeks off", "Paid for by the shop", LiveGoal(metric: .mrr, target: 3_000, currency: "EUR")),
            ("demo-herakles", "Be heard", "", LiveGoal(metric: .followers, target: 5_000)),
        ]
        for (index, (file, title, note, live)) in goals.enumerated() {
            guard let data = try? Data(contentsOf: URL(filePath: path).appending(path: "\(file).jpg")) else { continue }
            await dashboard.addGoal(data)
            dashboard.goals[index].title = title
            dashboard.goals[index].note = note
            dashboard.goals[index].live = live
            if live == nil { (dashboard.goals[index].done, dashboard.goals[index].total) = (3, 8) }
        }
        dashboard.page = .goals
        dashboard.visionYear = 2027
        await picture(SetupView(dashboard: dashboard), folder.appending(path: "mac-goals-filled.png"))
        for (index, goal) in dashboard.goals.enumerated() {
            let view = GoalProgress(goal: .constant(goal), snapshot: dashboard.snapshot).background(Color.panel)
            await picture(view, folder.appending(path: "mac-goal-progress-\(index).png"))
        }
        dashboard.goals = []
    }

    private static func picture(_ view: some View, _ file: URL, after time: Duration = .milliseconds(400)) async {
        let host = NSHostingView(rootView: view)
        host.frame.size = host.fittingSize
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        try? await Task.sleep(for: time)
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(host.bounds.width * 2), pixelsHigh: Int(host.bounds.height * 2), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return }
        bitmap.size = host.bounds.size
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
    }
}
#endif
