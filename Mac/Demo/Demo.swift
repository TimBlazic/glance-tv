#if DEBUG
import AppKit
import Core
import Feeds
import SwiftUI

/// For trying the app without real accounts: -demo <folder> keeps everything in that folder and reads agents from its "claude" folder.
/// -pages <folder> saves a picture of every page, -commands <file> runs the lines written to that file.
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
        dashboard.page = .x
        dashboard.xSpending = XSpending(dollars: 1.98, isUsedUp: true, startsOver: Date(timeIntervalSince1970: 1_801_440_000))
        await picture(SetupView(dashboard: dashboard), folder.appending(path: "mac-x-limit.png"))
        await picture(SendView(dashboard: dashboard), folder.appending(path: "mac-send.png"))
        print("pages: done")
        fflush(stdout)
    }

    private static func picture(_ view: some View, _ file: URL) async {
        let host = NSHostingView(rootView: view)
        host.frame.size = host.fittingSize
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        try? await Task.sleep(for: .milliseconds(400))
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
