import Core
import Foundation

/// Claude Code hands its plan limits only to the status line command. This puts a small script in that place,
/// which keeps a copy of the limits and then runs the status line that was there before.
public struct ClaudeLimits: Sendable {
    public enum Problem: Error { case unreadableSettings }

    private let settings: URL
    private let folder: URL

    public init(settings: URL = URL.homeDirectory.appending(path: ".claude/settings.json"), folder: URL) {
        // Settings are often a link into a folder of dotfiles, and replacing the link would cut that connection.
        self.settings = settings.resolvingSymlinksInPath()
        self.folder = folder
    }

    private var script: URL { folder.appending(path: "statusline.sh") }
    private var limits: URL { folder.appending(path: "claude-limits.json") }
    private var before: URL { folder.appending(path: "statusline-before.json") }
    private var command: String { "/bin/sh \(Self.quoted(script.path))" }

    public var isConnected: Bool { (try? current())?.statusLine.command.string == command }

    public func connect() throws {
        let settings = try current()
        guard settings.statusLine.command.string != command else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let old = settings.statusLine
        if let raw = old.raw { try JSONSerialization.data(withJSONObject: raw).write(to: before, options: .atomic) } else { try? FileManager.default.removeItem(at: before) }
        try Data(source(before: old.command.string).utf8).write(to: script, options: .atomic)
        var new = old.raw as? [String: Any] ?? ["type": "command"]
        new["command"] = command
        try replace(with: new)
    }

    public func disconnect() throws {
        // Somebody else changed the status line since, so it is theirs now.
        if isConnected { try replace(with: JSON(data: (try? Data(contentsOf: before)) ?? Data())?.raw) }
        for file in [script, limits, before] { try? FileManager.default.removeItem(at: file) }
    }

    /// Nil until Claude Code has run once since connecting.
    public func read(now: Date = .now) -> (updated: Date, meters: [UsageMeter])? {
        guard let data = try? Data(contentsOf: limits), let json = JSON(data: data),
              let updated = try? FileManager.default.attributesOfItem(atPath: limits.path)[.modificationDate] as? Date else { return nil }
        let meters = [("five_hour", UsageMeter.Window.fiveHours), ("seven_day", .week)].compactMap { key, window -> UsageMeter? in
            guard let used = json[key].used_percentage.number else { return nil }
            let resets = json[key].resets_at.date
            // The window started over and nobody has used Claude since.
            if let resets, resets <= now { return UsageMeter(tool: "Claude", window: window, percent: 0) }
            return UsageMeter(tool: "Claude", window: window, percent: Int(used.rounded()), resets: resets)
        }
        return (updated, meters)
    }

    private func source(before: String?) -> String {
        let copy = Self.quoted(limits.path)
        return """
        #!/bin/sh
        umask 077
        input=$(cat)
        if printf '%s' "$input" | /usr/bin/plutil -extract rate_limits json -o \(copy).$$ - >/dev/null 2>&1
        then mv -f \(copy).$$ \(copy)
        else rm -f \(copy).$$
        fi
        \(before.map { "printf '%s' \"$input\" | /bin/sh -c \(Self.quoted($0))" } ?? "")

        """
    }

    private static func quoted(_ text: String) -> String { "'\(text.replacing("'", with: "'\\''"))'" }

    private func current() throws -> JSON {
        guard FileManager.default.fileExists(atPath: settings.path) else { return JSON([String: Any]()) }
        guard let json = JSON(data: try Data(contentsOf: settings)), json.raw is [String: Any] else { throw Problem.unreadableSettings }
        return json
    }

    private func replace(with statusLine: Any?) throws {
        guard var all = try current().raw as? [String: Any] else { throw Problem.unreadableSettings }
        all["statusLine"] = statusLine
        let data = try JSONSerialization.data(withJSONObject: all, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        let mode = try? FileManager.default.attributesOfItem(atPath: settings.path)[.posixPermissions]
        try FileManager.default.createDirectory(at: settings.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: settings, options: .atomic)
        if let mode { try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: settings.path) }
    }
}
