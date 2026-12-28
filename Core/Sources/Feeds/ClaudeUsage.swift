import Core
import Foundation

/// Asks Claude Code for its /usage report. Claude Code uses its own sign-in for that and asks no model, so it takes nothing from the plan.
/// This also works for people who use only the Claude app and never open a terminal.
public actor ClaudeUsage {
    public enum Reading: Equatable, Sendable {
        case limits([UsageMeter], read: Date)
        case signedOut, noAnswer, missing
    }

    /// The last numbers, also after a restart. Claude often refuses to answer for some minutes when several apps ask for the same report.
    public struct Limits: Codable, Equatable, Sendable {
        public var meters: [UsageMeter]
        public var read: Date

        public init(meters: [UsageMeter], read: Date) {
            self.meters = meters
            self.read = read
        }
    }

    public typealias Run = @Sendable (_ arguments: [String]) async -> Data?

    private let run: Run?
    private let file: URL?
    private var last: Date?
    private var failures = 0
    private var isReading = false
    private var hasCost = false

    public init(folder: URL, file: URL) {
        self.file = file
        let home = URL.homeDirectory.path
        let places = ["\(home)/.local/bin/claude", "\(home)/.claude/local/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
        if let path = places.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) {
            run = { arguments in await Self.launch(path, arguments, in: folder) }
        } else {
            run = nil
        }
    }

    init(file: URL? = nil, run: Run?) {
        self.file = file
        self.run = run
    }

    /// Without the windows that have started over since.
    public func saved(now: Date = .now) -> Limits? {
        guard let file, let data = try? Data(contentsOf: file), var limits = try? JSONDecoder().decode(Limits.self, from: data) else { return nil }
        limits.meters.removeAll { ($0.resets ?? limits.read + ($0.window == .week ? 7 * 86_400 : 5 * 3_600)) <= now }
        return limits.meters.isEmpty ? nil : limits
    }

    public func forget() {
        if let file { try? FileManager.default.removeItem(at: file) }
        last = nil
        failures = 0
    }

    /// Nil when it is not time to ask yet: every ten minutes, and sooner after a failure.
    /// When the person asks, a minute after the last answer is enough.
    public func read(isAsked: Bool = false, now: Date = .now) async -> Reading? {
        let pause: TimeInterval = isAsked ? (failures == 0 ? 60 : 0) : [600, 60, 120, 300][failures < 4 ? failures : 0]
        guard !isReading, !hasCost, last.map({ now.timeIntervalSince($0) >= pause }) ?? true else { return nil }
        isReading = true
        defer { isReading = false }
        let reading = await ask(now)
        last = now
        if case .limits(let meters, let read) = reading {
            failures = 0
            if let file { try? JSONEncoder().encode(Limits(meters: meters, read: read)).write(to: file, options: .atomic) }
        } else {
            failures += 1
            // The next person to sign in may be someone else.
            if reading == .signedOut, let file { try? FileManager.default.removeItem(at: file) }
        }
        return reading
    }

    private func ask(_ now: Date) async -> Reading {
        guard let run else { return .missing }
        // No settings, tools or servers, so that nothing of the person's own runs.
        let output = await run([
            "-p", "/usage", "--output-format", "stream-json", "--verbose", "--no-session-persistence",
            "--setting-sources", "", "--strict-mcp-config", "--tools", "",
        ])
        let lines = (output ?? Data()).split(separator: UInt8(ascii: "\n")).compactMap { JSON(data: Data($0)) }
        // The report is free. Should a version of Claude Code ever send it to a model instead, never ask again.
        hasCost = lines.contains { $0.type.string == "result" && ($0.num_turns.int ?? 0 > 0 || $0.total_cost_usd.number ?? 0 > 0) }
        if let rows = lines.lazy.map(\.usage_report.rate_limits.limits).first(where: \.exists)?.array {
            let meters = rows.compactMap { row -> UsageMeter? in
                guard let percent = row.percent.number, let window = ["session": UsageMeter.Window.fiveHours, "weekly_all": .week][row.kind.string ?? ""] else { return nil }
                return UsageMeter(tool: "Claude", window: window, percent: Int(percent.rounded()), resets: row.resets_at.date)
            }
            if !meters.isEmpty { return .limits(meters, read: now) }
        }
        let status = await run(["auth", "status"]).flatMap { JSON(data: $0) }
        return status?.loggedIn.raw as? Bool == false ? .signedOut : .noAnswer
    }

    private static func launch(_ path: String, _ arguments: [String], in folder: URL) async -> Data? {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .utility).async {
                let process = Process(), output = Pipe()
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                process.executableURL = URL(filePath: path)
                process.arguments = arguments
                process.currentDirectoryURL = folder
                process.environment = ["HOME": URL.homeDirectory.path, "USER": NSUserName(), "PATH": "/usr/bin:/bin:/opt/homebrew/bin:/usr/local/bin", "DISABLE_AUTOUPDATER": "1"]
                process.standardInput = FileHandle.nullDevice
                process.standardOutput = output
                process.standardError = FileHandle.nullDevice
                guard (try? process.run()) != nil else { return done.resume(returning: nil) }
                let timeout = DispatchWorkItem { process.terminate() }
                DispatchQueue.global().asyncAfter(deadline: .now() + 30, execute: timeout)
                let data = try? output.fileHandleForReading.readToEnd()
                process.waitUntilExit()
                timeout.cancel()
                done.resume(returning: data)
            }
        }
    }
}
