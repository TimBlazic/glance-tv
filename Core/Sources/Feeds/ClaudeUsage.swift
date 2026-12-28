import Core
import Foundation

/// Asks Claude Code for its /usage report. Claude Code uses its own sign-in for that and asks no model, so it takes nothing from the plan.
/// This also works for people who use only the Claude app and never open a terminal.
public actor ClaudeUsage {
    public enum Reading: Equatable, Sendable {
        case limits([UsageMeter], read: Date)
        /// Claude gives no numbers for now, which happens when several apps ask too often.
        case refused(next: Date)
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
    private var refusals = 0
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
        refusals = 0
    }

    /// Until when not even the person can ask, as Claude Code itself waits five minutes after a refusal.
    public func wait(now: Date = .now) -> Date? {
        guard refusals > 0, let last, last + 300 > now else { return nil }
        return last + 300
    }

    /// Nil when it is not time to ask yet: every 15 minutes, sooner after a failure and later after each refusal.
    /// When the person asks, a minute after the last answer is enough.
    public func read(isAsked: Bool = false, now: Date = .now) async -> Reading? {
        if last == nil, let read = saved(now: now)?.read, read <= now { last = read }
        let pause: TimeInterval = if refusals > 0 {
            isAsked ? 300 : Self.pause(after: refusals)
        } else if isAsked {
            failures == 0 ? 60 : 0
        } else {
            failures > 0 && failures < 4 ? [60, 120, 300][failures - 1] : 900
        }
        guard !isReading, !hasCost, last.map({ now.timeIntervalSince($0) >= pause }) ?? true else { return nil }
        isReading = true
        defer { isReading = false }
        var reading = await ask(now)
        last = now
        if case .refused = reading {
            refusals += 1
            failures = 0
            reading = .refused(next: now + Self.pause(after: refusals))
            return reading
        }
        refusals = 0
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

    private static func pause(after refusals: Int) -> TimeInterval { min(3_600, 900 * pow(2, Double(refusals - 1))) }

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
        let hasReport = lines.contains { $0.usage_report.rate_limits.exists && !$0.usage_report.rate_limits.limits.exists }
        let status = await run(["auth", "status"]).flatMap { JSON(data: $0) }
        return status?.loggedIn.raw as? Bool == false ? .signedOut : hasReport && !hasCost ? .refused(next: now) : .noAnswer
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
