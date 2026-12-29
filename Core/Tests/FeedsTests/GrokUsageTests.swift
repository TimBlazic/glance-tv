import Core
import Foundation
import Testing
@testable import Feeds

@Suite struct GrokUsageTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)

    private func save(_ name: String, _ key: String, _ body: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("\"\(key)\"\n\(body)".utf8).write(to: folder.appending(path: name))
    }

    private func usage(_ percent: Double, read: Date, resets: Date) -> String {
        "{\"value\":{\"reading\":{\"readAtMs\":\(read.timeIntervalSince1970 * 1_000),\"usage\":{\"percentUsed\":\(percent),\"nextResetMs\":\(resets.timeIntervalSince1970 * 1_000)}}}}"
    }

    @Test func readsTheNewestWeek() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try save("a.kblob", "someone.weekly-usage.cache", usage(12, read: now - 9_000, resets: now + 60))
        try save("b.kblob", "someone.weekly-usage.cache", usage(62.7, read: now - 600, resets: now + 86_400))
        try save("c.kblob", "someone.chat", usage(99, read: now, resets: now + 86_400))
        #expect(GrokUsage(folder: folder).read(now: now) == UsageMeter(tool: "Grok Bot", window: .week, percent: 63, resets: now + 86_400, read: now - 600))
    }

    @Test func aWeekThatIsOverDoesNotCount() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try save("a.kblob", "someone.weekly-usage.cache", usage(80, read: now - 90_000, resets: now))
        #expect(GrokUsage(folder: folder).read(now: now) == nil)
    }

    @Test func anotherFormatIsNoReading() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(GrokUsage(folder: folder).read(now: now) == nil && !GrokUsage(folder: folder).isAvailable)
        try save("a.kblob", "someone.weekly-usage.cache", "{\"value\":{\"reading\":{\"percent\":5}}}")
        try save("b.kblob", "someone.weekly-usage.cache", "not JSON")
        #expect(GrokUsage(folder: folder).read(now: now) == nil && GrokUsage(folder: folder).isAvailable)
    }
}
