import Core
import Foundation

/// What one Claude Code session is doing, worked out from its transcript line by line.
struct Transcript {
    enum Pending { case question(String), tool(String), end }
    enum State { case asks(String, isGuess: Bool), works, done }

    static let quiet: TimeInterval = 5 * 60

    var id: String?
    var startFolder: String?
    var folder: String?
    var title: String?
    var prompt: String?
    var prompted: Date?
    var said: String?
    var last = Date.distantPast
    var isInTurn = false
    var pending: Pending?
    var steps: [Agents.Step] = []
    /// By reply, because one reply spans several lines that repeat its usage.
    var tokens: [String: (date: Date, count: Int)] = [:]

    mutating func read(_ line: Data) {
        guard let entry = JSON(data: line) else { return }
        if entry.type.string == "custom-title" {
            title = entry.customTitle.string ?? title
            return
        }
        guard let time = entry.timestamp.date else { return }
        switch entry.type.string {
        case "user": readPerson(entry, time)
        case "assistant": readAgent(entry, time)
        default: break
        }
    }

    private mutating func note(_ entry: JSON) {
        id = id ?? entry.sessionId.string
        startFolder = startFolder ?? entry.cwd.string
        folder = entry.cwd.string ?? folder
    }

    private mutating func readPerson(_ entry: JSON, _ time: Date) {
        note(entry)
        guard !entry.isMeta.bool, !entry.isCompactSummary.bool else { return }
        let content = entry.message.content
        if content.list.contains(where: { $0.type.string == "tool_result" }) {
            let ended = if case .end = pending { true } else { false }
            last = time
            pending = nil
            isInTurn = !ended
            return
        }
        // Task notifications and other automatic messages are not the person's answer.
        if let kind = entry.origin.kind.string, kind != "human" { return }
        let text = Self.typed(Self.text(in: content))
        let hasImage = content.list.contains { $0.type.string == "image" }
        guard hasImage || !text.isEmpty, text.wholeMatch(of: /<[a-z][\s\S]*/) == nil else { return }
        last = time
        pending = nil
        said = nil
        if text.hasPrefix("[Request interrupted") {
            isInTurn = false
            return
        }
        if !text.isEmpty { prompt = Self.oneLine(text, 200) }
        prompted = time
        steps = []
        isInTurn = true
    }

    private mutating func readAgent(_ entry: JSON, _ time: Date) {
        note(entry)
        last = time
        isInTurn = true
        let message = entry.message, usage = message.usage
        if usage.exists {
            let count = (usage.input_tokens.int ?? 0) + (usage.output_tokens.int ?? 0) + (usage.cache_creation_input_tokens.int ?? 0)
            tokens[message.id.string ?? "\(time)"] = (time, count)
        }
        let text = Self.text(in: message.content)
        if !text.isEmpty { said = text }
        if let call = message.content.list.last(where: { $0.type.string == "tool_use" }) {
            pending = Self.pending(call)
            if case .tool(let text) = pending, call.input.description.string != nil {
                steps = steps.suffix(4) + [.init(time: time, text: text)]
            }
        }
        if message.stop_reason.string == "end_turn" {
            isInTurn = false
            pending = nil
        }
    }

    func state(now: Date) -> State {
        if !isInTurn {
            return said.flatMap(Self.question).map { .asks($0, isGuess: false) } ?? .done
        }
        if case .question(let text) = pending { return .asks(text, isGuess: false) }
        guard now.timeIntervalSince(last) > Self.quiet else { return .works }
        if case .tool(let text) = pending { return .asks("Waiting for your OK, or still running: \(text)", isGuess: true) }
        return .asks("It went quiet in the middle of its work", isGuess: true)
    }

    /// The end of its last message without the question itself.
    func context(without question: String) -> String? {
        guard let said else { return nil }
        let rest = Self.paragraphs(said).filter { $0 != question }
        return rest.last.map { Self.oneLine($0, 320) }
    }

    private static func pending(_ call: JSON) -> Pending {
        let name = call.name.string ?? "", input = call.input
        if name == "AskUserQuestion" { return .question(oneLine(input.questions.list.first?.question.string ?? "It has a question for you", 300)) }
        if name == "ExitPlanMode" { return .question("It has a plan ready for you to approve") }
        // Sessions of a Claude project end their turn with this call instead of a closing message.
        if name.hasSuffix("__no_reply_needed") { return .end }
        return .tool(oneLine(input.description.string ?? input.command.string ?? input.file_path.string ?? name, 120))
    }

    static func text(in content: JSON) -> String {
        content.string ?? content.list.filter { $0.type.string == "text" }.compactMap(\.text.string).joined(separator: "\n\n")
    }

    /// What the person wrote, without the notes that the app wraps around it.
    static func typed(_ text: String) -> String {
        if let wake = text.firstMatch(of: /<wake\b[\s\S]*?<message\b[^>]*>([\s\S]*?)<\/message>/) {
            return wake.1.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text
            .replacing(/<(system-reminder|thread_context)\b[^>]*>[\s\S]*?<\/\1>/, with: "")
            .replacing(/<\/?pasted_content[^>]*>/, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func paragraphs(_ text: String) -> [String] {
        text.replacing(/```[\s\S]*?```/, with: "")
            .replacing(/\[([^\]]+)\]\([^)]*\)/) { $0.1 }
            .replacing(/[*`#>]+/, with: "")
            .split(separator: /\n\s*\n/)
            .map { $0.replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// The paragraph that asks something, if the message ends by asking.
    static func question(in text: String) -> String? {
        paragraphs(text).suffix(2).last { $0.contains(/\?["”»)]?(\s|$)/) }.map { oneLine($0, 300) }
    }

    static func oneLine(_ text: String, _ limit: Int) -> String {
        let line = text.replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespaces)
        return line.count > limit ? line.prefix(limit - 1).trimmingCharacters(in: .whitespaces) + "…" : line
    }
}
