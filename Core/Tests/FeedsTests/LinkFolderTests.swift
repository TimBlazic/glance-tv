import Foundation
import Testing
@testable import Feeds

final class LinkFolderTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let video = "https://youtu.be/abc123"

    init() throws { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: folder) }

    private func write(_ text: String, _ name: String, age: TimeInterval = 0) throws {
        let file = folder.appending(path: name)
        try Data(text.utf8).write(to: file)
        try FileManager.default.setAttributes([.creationDate: Date.now - age], ofItemAtPath: file.path)
    }

    private func names(_ path: String = "") throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(atPath: folder.appending(path: path).path))
    }

    @Test func takesEachLinkOnceOldestFirst() throws {
        let song = "https://music.apple.com/si/album/a/1?i=2"
        try write(song + "\n", "new.txt")
        try write(video, "old.txt", age: 60)
        #expect(try LinkFolder(folder).take() == [video, song])
        #expect(try LinkFolder(folder).take() == [])
        #expect(try names() == ["Done"])
        #expect(try names("Done") == ["old.txt", "new.txt"])
    }

    @Test func keepsBothFilesWithTheSameName() throws {
        for _ in 0..<2 {
            try write(video, "Link.txt")
            #expect(try LinkFolder(folder).take() == [video])
        }
        #expect(try names("Done").count == 2)
    }

    @Test func leavesEverythingElseAlone() throws {
        try write("https://example.com/watch?v=abc", "other site.txt")
        try write("file:///etc/passwd", "file.txt")
        try write("\(video)\nhttps://example.com", "two lines.txt")
        try write("https://youtu.be/../../x", "path.txt")
        try write(video + String(repeating: " ", count: 3_000), "large.txt")
        try write(video, "link.html")
        try write("", "empty.txt")
        try Data([0xff, 0xfe, 0x00]).write(to: folder.appending(path: "binary.txt"))
        try FileManager.default.createDirectory(at: folder.appending(path: "folder.txt"), withIntermediateDirectories: true)
        let outside = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).txt")
        try Data(video.utf8).write(to: outside)
        defer { try? FileManager.default.removeItem(at: outside) }
        try FileManager.default.createSymbolicLink(at: folder.appending(path: "symbolic.txt"), withDestinationURL: outside)
        let before = try names()
        #expect(try LinkFolder(folder).take() == [])
        #expect(try names() == before)
    }

    @Test func takesAFewAtATime() throws {
        for index in 0..<7 { try write(video, "\(index).txt") }
        #expect(try LinkFolder(folder).take().count == 5)
        #expect(try LinkFolder(folder).take().count == 2)
    }

    @Test func saysWhenTheFolderIsGone() throws {
        try FileManager.default.removeItem(at: folder)
        #expect(throws: (any Error).self) { try LinkFolder(folder).take() }
    }
}
