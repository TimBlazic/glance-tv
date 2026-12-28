import Core
import Foundation

/// Reads the transcripts that Claude Code already writes on this Mac. It only reads, and nothing leaves the Mac except to the paired TV.
public actor ClaudeFeed {
    public struct Reading: Sendable {
        public var agents: Agents
        public var projects: [Usage.Share]
    }

    private struct File {
        var offset: UInt64 = 0
        var rest = Data()
        var transcript = Transcript()
        var isPart = false
    }

    private static let day: TimeInterval = 86_400
    private let folder: URL
    private var files: [URL: File] = [:]
    private var roots: [String: String?] = [:]

    public init(folder: URL = URL.homeDirectory.appending(path: ".claude/projects")) { self.folder = folder }

    public nonisolated var isAvailable: Bool { FileManager.default.fileExists(atPath: folder.path) }

    public func read(now: Date = .now) -> Reading {
        let found = transcripts(since: now - 7 * Self.day)
        files = files.filter { found[$0.key] != nil }
        for (url, size) in found { update(url, size) }
        return summary(now: now)
    }

    private func transcripts(since: Date) -> [URL: UInt64] {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        guard let items = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys) else { return [:] }
        var found: [URL: UInt64] = [:]
        for case let url as URL in items where url.pathExtension == "jsonl" {
            guard let values = try? url.resourceValues(forKeys: Set(keys)), let size = values.fileSize,
                  values.contentModificationDate ?? .distantPast > since else { continue }
            found[url] = UInt64(size)
        }
        return found
    }

    private func update(_ url: URL, _ size: UInt64) {
        var file = files[url] ?? File()
        if size < file.offset { file = File() }
        file.isPart = url.pathComponents.contains("subagents") || url.lastPathComponent.hasPrefix("agent-")
        defer { files[url] = file }
        guard size > file.offset, let handle = try? FileHandle(forReadingFrom: url) else { return }
        defer { try? handle.close() }
        guard (try? handle.seek(toOffset: file.offset)) != nil else { return }
        // Only the bytes written since the last look: transcripts grow to tens of megabytes.
        while autoreleasepool(invoking: {
            guard let chunk = try? handle.read(upToCount: 4_000_000), !chunk.isEmpty else { return false }
            file.offset += UInt64(chunk.count)
            file.rest.append(chunk)
            guard let end = file.rest.lastIndex(of: 10) else { return true }
            for line in file.rest[..<end].split(separator: 10) where Self.matters(line) { file.transcript.read(Data(line)) }
            file.rest = Data(file.rest[(end + 1)...])
            return true
        }) {}
    }

    private static let kinds = ["\"user\"", "\"assistant\"", "\"custom-title\""].map { Data($0.utf8) }
    private static func matters(_ line: Data) -> Bool { kinds.contains { line.firstRange(of: $0) != nil } }

    private func summary(now: Date) -> Reading {
        let midnight = Calendar.current.startOfDay(for: now)
        var agents = Agents(questions: [])
        // Opening an old session touches its file, so the file's date alone would bring back questions from weeks ago.
        for (url, file) in files where !file.isPart && now.timeIntervalSince(file.transcript.last) < Self.day {
            let transcript = file.transcript
            let id = transcript.id ?? url.lastPathComponent, project = project(of: transcript)
            switch transcript.state(now: now) {
            case .asks(let text, let isGuess):
                agents.questions.append(.init(
                    id: id, text: text, context: transcript.context(without: text), project: project, tool: "Claude",
                    asked: transcript.last, steps: transcript.steps, isGuess: isGuess
                ))
            case .works:
                agents.running.append(.init(id: id, project: project, text: transcript.steps.last?.text ?? transcript.prompt ?? "Working", time: transcript.prompted ?? transcript.last))
            case .done where transcript.last >= midnight:
                let text = transcript.said.flatMap { Transcript.paragraphs($0).first } ?? transcript.prompt ?? "Finished"
                agents.finished.append(.init(id: id, project: project, text: Transcript.oneLine(text, 120), time: transcript.last))
            case .done: break
            }
        }
        agents.questions.sort { ($0.isGuess ? 1 : 0, -$0.asked.timeIntervalSince1970) < ($1.isGuess ? 1 : 0, -$1.asked.timeIntervalSince1970) }
        agents.questions = Array(agents.questions.prefix(12))
        agents.running.sort { $0.time > $1.time }
        agents.finished.sort { $0.time > $1.time }
        agents.finished = Array(agents.finished.prefix(12))
        return Reading(agents: agents, projects: shares(now: now))
    }

    private func shares(now: Date) -> [Usage.Share] {
        var totals: [String: Int] = [:]
        for file in files.values {
            let count = file.transcript.tokens.values.reduce(0) { $0 + (now.timeIntervalSince($1.date) < 7 * Self.day ? $1.count : 0) }
            if count > 0 { totals[project(of: file.transcript), default: 0] += count }
        }
        let all = totals.values.reduce(0, +)
        return totals.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(5).compactMap {
            let percent = Int((Double($0.value) / Double(all) * 100).rounded())
            return percent > 0 ? .init(project: $0.key, tool: "Claude", percent: percent) : nil
        }
    }

    /// A session often starts in a folder of many projects and then moves into one, so the repository it is in now comes first.
    private func project(of transcript: Transcript) -> String {
        if let folder = transcript.startFolder, let match = folder.firstMatch(of: /\/conductor\/workspaces\/([^\/]+)\//) { return String(match.1) }
        if let root = [transcript.folder, transcript.startFolder].lazy.compactMap({ $0 }).compactMap({ self.root(of: $0) }).first {
            return URL(filePath: root).lastPathComponent
        }
        let name = transcript.startFolder.map { URL(filePath: $0).lastPathComponent } ?? "Unknown project"
        // Scratch folders of the desktop app have a date or a long code for a name.
        return name.contains(/^(scratch-\d{4}|[\da-f]{8}-[\da-f]{4})-/) ? transcript.title ?? "Scratch" : name
    }

    private func root(of folder: String) -> String? {
        if let known = roots[folder] { return known }
        var url = URL(filePath: folder.components(separatedBy: "/.claude/worktrees/")[0]).standardizedFileURL
        while url.path != "/", !FileManager.default.fileExists(atPath: url.appending(path: ".git").path) { url.deleteLastPathComponent() }
        let root = url.path == "/" ? nil : url.path
        roots[folder] = .some(root)
        return root
    }
}
