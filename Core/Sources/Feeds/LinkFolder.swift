import Core
import Foundation

/// A folder that a shortcut on the iPhone saves links to, one small text file for each.
public struct LinkFolder: Sendable {
    static let largestFile = 2_048
    static let mostAtOnce = 5
    static let done = "Done"

    let folder: URL

    public init(_ folder: URL) { self.folder = folder }

    /// The links that wait, oldest first. Each file is moved before its link is returned, so no link comes back twice.
    /// Files that hold anything else stay where they are.
    public func take() throws -> [String] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .creationDateKey, .ubiquitousItemDownloadingStatusKey]
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)
        let waiting = files.compactMap { file -> (file: URL, created: Date)? in
            guard file.pathExtension.lowercased() == "txt", let values = try? file.resourceValues(forKeys: keys),
                  values.isRegularFile == true, let size = values.fileSize, (1...Self.largestFile).contains(size) else { return nil }
            if let status = values.ubiquitousItemDownloadingStatus, status == .notDownloaded {
                try? FileManager.default.startDownloadingUbiquitousItem(at: file)
                return nil
            }
            return (file, values.creationDate ?? .distantPast)
        }
        var links: [String] = []
        for (file, _) in waiting.sorted(by: { ($0.created, $0.file.path) < ($1.created, $1.file.path) }) where links.count < Self.mostAtOnce {
            guard let link = read(file) else { continue }
            try move(file)
            links.append(link)
        }
        return links
    }

    private func read(_ file: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        // The file may have grown since its size was read.
        guard let data = try? handle.read(upToCount: Self.largestFile + 1), data.count <= Self.largestFile,
              let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              SentLink.Target(text) != nil else { return nil }
        return text
    }

    private func move(_ file: URL) throws {
        let done = folder.appending(path: Self.done)
        try FileManager.default.createDirectory(at: done, withIntermediateDirectories: true)
        var target = done.appending(path: file.lastPathComponent)
        if FileManager.default.fileExists(atPath: target.path) {
            target = done.appending(path: "\(file.deletingPathExtension().lastPathComponent) \(UUID().uuidString).txt")
        }
        var problem: NSError?, failure: (any Error)?
        NSFileCoordinator().coordinate(writingItemAt: file, options: .forMoving, writingItemAt: target, options: .forReplacing, error: &problem) { from, to in
            do { try FileManager.default.moveItem(at: from, to: to) } catch { failure = error }
        }
        if let error = failure ?? problem { throw error }
    }
}
