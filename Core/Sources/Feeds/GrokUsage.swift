import Core
import Foundation

/// The weekly usage that the Grok Bot app keeps on this Mac. The format is its own, so whatever does not look right counts as no reading.
public struct GrokUsage: Sendable {
    private let folder: URL

    public init(folder: URL = URL.applicationSupportDirectory.appending(path: "Grok Bot/sand-client-persistence")) { self.folder = folder }

    public var isAvailable: Bool { FileManager.default.fileExists(atPath: folder.path) }

    /// Nil also when the week has started over since Grok Bot last looked.
    public func read(now: Date = .now) -> UsageMeter? {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { Self.meter(in: $0) }.max { $0.read! < $1.read! }
            .flatMap { ($0.resets ?? $0.read! + 7 * 86_400) > now ? $0 : nil }
    }

    /// The first line names what the file holds. The other files hold chats and stay unread.
    private static func meter(in file: URL) -> UsageMeter? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard let start = try? handle.read(upToCount: 512), let end = start.firstIndex(of: UInt8(ascii: "\n")),
              start[..<end].hasSuffix(".weekly-usage.cache\""), (try? handle.seek(toOffset: UInt64(end + 1))) != nil,
              let reading = (try? handle.readToEnd()).flatMap({ JSON(data: $0) })?.value.reading,
              let percent = reading.usage.percentUsed.number, let read = reading.readAtMs.number else { return nil }
        return UsageMeter(
            tool: "Grok Bot", window: .week, percent: Int(percent.rounded()),
            resets: reading.usage.nextResetMs.number.map { Date(timeIntervalSince1970: $0 / 1_000) }, read: Date(timeIntervalSince1970: read / 1_000)
        )
    }
}

private extension Data {
    func hasSuffix(_ text: String) -> Bool { suffix(text.utf8.count).elementsEqual(text.utf8) }
}
