import Core
import Foundation
import Testing
@testable import Feeds

@Suite final class ClaudeFeedTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    init() throws { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: folder) }

    private func stamp(_ ago: TimeInterval) -> String {
        (now - ago).formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }

    private func person(_ text: String, ago: TimeInterval, session: String = "s", more: [String: Any] = [:]) -> [String: Any] {
        ["type": "user", "sessionId": session, "cwd": folder.appending(path: "shop").path, "timestamp": stamp(ago), "message": ["content": text]].merging(more) { $1 }
    }

    private func agent(_ content: [[String: Any]], ago: TimeInterval, session: String = "s", stop: String? = nil, id: String = "m", output: Int = 10) -> [String: Any] {
        var message: [String: Any] = ["id": id, "content": content, "usage": ["input_tokens": 0, "output_tokens": output]]
        message["stop_reason"] = stop
        return ["type": "assistant", "sessionId": session, "cwd": folder.appending(path: "shop").path, "timestamp": stamp(ago), "message": message]
    }

    private func says(_ text: String) -> [String: Any] { ["type": "text", "text": text] }
    private func calls(_ name: String, _ input: [String: Any]) -> [String: Any] { ["type": "tool_use", "name": name, "input": input] }

    private func write(_ entries: [[String: Any]], to name: String = "s.jsonl") throws {
        let url = folder.appending(path: name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var data = Data()
        for entry in entries { data += try JSONSerialization.data(withJSONObject: entry) + Data("\n".utf8) }
        try put(data, at: url)
    }

    private func put(_ data: Data, at url: URL) throws {
        try data.write(to: url)
        try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: url.path)
    }

    private func read() async -> ClaudeFeed.Reading { await ClaudeFeed(folder: folder).read(now: now) }

    @Test func aQuestionAtTheEndWaitsForThePerson() async throws {
        try write([
            person("Build the shop", ago: 900),
            agent([says("The basket works on every page.\n\nShould I publish it?")], ago: 720, stop: "end_turn"),
        ])
        let question = try #require(await read().agents.questions.first)
        #expect(question.text == "Should I publish it?")
        #expect(question.context == "The basket works on every page.")
        #expect(question.project == "shop" && question.tool == "Claude" && !question.isGuess)
        #expect(abs(question.asked.timeIntervalSince(now - 720)) < 1)
    }

    @Test func anAnswerPutsItBackToWork() async throws {
        try write([
            person("Build the shop", ago: 900),
            agent([says("Should I publish it?")], ago: 720, stop: "end_turn"),
            person("Yes", ago: 60),
            agent([calls("Bash", ["description": "Run the tests", "command": "x"])], ago: 30),
        ])
        let agents = await read().agents
        #expect(agents.questions.isEmpty)
        #expect(agents.running.map(\.text) == ["Run the tests"])
        #expect(abs(try #require(agents.running.first).time.timeIntervalSince(now - 60)) < 1)
    }

    @Test func quietInTheMiddleIsOnlyAGuess() async throws {
        try write([person("Go", ago: 900), agent([calls("Bash", ["description": "Delete the old build"])], ago: 600)])
        let question = try #require(await read().agents.questions.first)
        #expect(question.isGuess)
        #expect(question.text.contains("Delete the old build"))
    }

    @Test func openDialogsAreQuestions() async throws {
        try write([person("Go", ago: 90), agent([calls("AskUserQuestion", ["questions": [["question": "Blue or green?"]]])], ago: 10)])
        let question = try #require(await read().agents.questions.first)
        #expect(question.text == "Blue or green?" && !question.isGuess)
    }

    @Test func finishedAndInterruptedOnesAskNothing() async throws {
        try write([person("Go", ago: 90, session: "a"), agent([says("All done.")], ago: 10, session: "a", stop: "end_turn")], to: "a.jsonl")
        try write([person("Go", ago: 90, session: "b"), agent([says("Which one?")], ago: 20, session: "b"), person("[Request interrupted by user]", ago: 10, session: "b")], to: "b.jsonl")
        let agents = await read().agents
        #expect(agents.questions.isEmpty && agents.running.isEmpty)
        #expect(agents.finished.contains { $0.text == "All done." })
    }

    @Test func automaticMessagesAreNotAnswers() async throws {
        try write([
            person("Go", ago: 900),
            agent([says("Which colour?")], ago: 800, stop: "end_turn"),
            person("<task-notification>done</task-notification>", ago: 700),
            person("A task ended", ago: 600, more: ["origin": ["kind": "task-notification"]]),
        ])
        #expect(await read().agents.questions.map(\.text) == ["Which colour?"])
    }

    @Test func oldSessionsAndHelpersStayOut() async throws {
        try write([person("Go", ago: 200_000, session: "old"), agent([says("Still there?")], ago: 190_000, session: "old", stop: "end_turn")], to: "old.jsonl")
        try write([person("Go", ago: 50), agent([says("Ready?")], ago: 40, stop: "end_turn")], to: "s/subagents/agent-1.jsonl")
        #expect(await read().agents.questions.isEmpty)
    }

    @Test func readsOnlyWhatWasAddedAndWaitsForWholeLines() async throws {
        let feed = ClaudeFeed(folder: folder), url = folder.appending(path: "s.jsonl")
        try write([person("Go", ago: 90), agent([says("Which one?")], ago: 80, stop: "end_turn")])
        #expect(await feed.read(now: now).agents.questions.count == 1)
        let line = try JSONSerialization.data(withJSONObject: person("The first", ago: 5))
        let before = try Data(contentsOf: url)
        try put(before + line.prefix(40), at: url)
        #expect(await feed.read(now: now).agents.questions.count == 1)
        try put(before + line + Data("\n".utf8), at: url)
        let agents = await feed.read(now: now).agents
        #expect(agents.questions.isEmpty && agents.running.count == 1)
    }

    @Test func usageIsSharedByProjectAndCountsAReplyOnce() async throws {
        try write([agent([says("a")], ago: 50, id: "1", output: 300), agent([says("b")], ago: 49, id: "1", output: 300)])
        var other = agent([says("c")], ago: 40, session: "t", id: "2", output: 100)
        other["cwd"] = folder.appending(path: "site").path
        try write([other], to: "t.jsonl")
        #expect(await read().projects.map { "\($0.project) \($0.percent)" } == ["shop 75", "site 25"])
    }
}

@Suite final class ClaudeLimitsTests {
    private let folder = URL.temporaryDirectory.appending(path: "it's \(UUID().uuidString)")
    private var settings: URL { folder.appending(path: "settings.json") }
    private var limits: ClaudeLimits { ClaudeLimits(settings: settings, folder: folder.appending(path: "own")) }

    init() throws { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: folder) }

    private func run(_ input: String) throws -> String {
        let command = try #require(JSON(data: Data(contentsOf: settings))?.statusLine.command.string)
        let process = Process(), stdin = Pipe(), stdout = Pipe()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", command]
        process.standardInput = stdin
        process.standardOutput = stdout
        try process.run()
        try stdin.fileHandleForWriting.write(contentsOf: Data(input.utf8))
        try stdin.fileHandleForWriting.close()
        let output = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: output, as: UTF8.self)
    }

    @Test func keepsTheOldStatusLineAndPutsItBack() throws {
        let before = #"{"model":"m","statusLine":{"command":"cat | tr a-z A-Z; echo 'it''s'","padding":2,"type":"command"}}"#
        try Data(before.utf8).write(to: settings)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: settings.path)
        try limits.connect()
        try limits.connect()
        #expect(limits.isConnected)
        let changed = try #require(JSON(data: Data(contentsOf: settings)))
        #expect(changed.model.string == "m" && changed.statusLine.padding.int == 2)
        #expect(try FileManager.default.attributesOfItem(atPath: settings.path)[.posixPermissions] as? Int == 0o600)

        let output = try run(#"{"rate_limits":{"five_hour":{"used_percentage":12.6,"resets_at":4000000000},"seven_day":{"used_percentage":40}}}"#)
        #expect(output.contains("RATE_LIMITS") && output.contains("its"))
        #expect(limits.read()?.meters.map(\.percent) == [13, 40])
        #expect(try run(#"{"model":"no limits here"}"#).contains("NO LIMITS"))
        #expect(limits.read()?.meters.count == 2)

        try limits.disconnect()
        #expect(!limits.isConnected && limits.read() == nil)
        let after = try #require(JSON(data: Data(contentsOf: settings))?.raw as? NSDictionary)
        #expect(after == JSON(data: Data(before.utf8))?.raw as? NSDictionary)
    }

    @Test func worksWithoutSettingsAndLeavesNothingBehind() throws {
        try limits.connect()
        #expect(try run("{}").isEmpty)
        #expect(limits.read() == nil)
        try limits.disconnect()
        #expect(JSON(data: try Data(contentsOf: settings))?.statusLine.exists == false)
    }

    @Test func neverOverwritesSettingsItCannotRead() throws {
        try Data("{ broken".utf8).write(to: settings)
        #expect(throws: (any Error).self) { try limits.connect() }
        #expect(try String(contentsOf: settings, encoding: .utf8) == "{ broken")
    }

    @Test func leavesAStatusLineThatSomebodyElseSetSince() throws {
        try limits.connect()
        try Data(#"{"statusLine":{"command":"mine","type":"command"}}"#.utf8).write(to: settings)
        try limits.disconnect()
        #expect(JSON(data: try Data(contentsOf: settings))?.statusLine.command.string == "mine")
    }

    @Test func aWindowThatStartedOverIsEmpty() throws {
        try limits.connect()
        _ = try run(#"{"rate_limits":{"five_hour":{"used_percentage":90,"resets_at":1000}}}"#)
        #expect(limits.read()?.meters == [UsageMeter(tool: "Claude", window: .fiveHours, percent: 0)])
    }
}
