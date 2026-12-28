import CryptoKit
import Foundation

public struct Photo: Codable, Equatable, Hashable, Identifiable, Sendable {
    /// The SHA-256 of the file, so a changed picture always gets a new id.
    public let id: String

    public init(id: String) { self.id = id }

    public init(contents: Data) {
        id = SHA256.hash(data: contents).map { String(format: "%02x", $0) }.joined()
    }

    /// Ids arrive over the network and become file names.
    var isValid: Bool {
        id.utf8.count == 64 && id.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}

public struct PictureStore: Sendable {
    let folder: URL

    public init(folder: URL) { self.folder = folder }

    public static var caches: PictureStore {
        PictureStore(folder: URL.cachesDirectory.appending(path: "Pictures"))
    }

    public func url(for picture: Photo) -> URL? {
        let file = folder.appending(path: picture.id)
        return picture.isValid && FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    public func missing(from pictures: [Photo]) -> [Photo] {
        pictures.filter { $0.isValid && url(for: $0) == nil }
    }

    func save(_ contents: Data, as picture: Photo) throws {
        guard Photo(contents: contents) == picture else { throw LinkError.badMessage }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try contents.write(to: folder.appending(path: picture.id), options: .atomic)
    }

    /// Keeps the contents and returns the name they are known by.
    public func add(_ contents: Data) throws -> Photo {
        let picture = Photo(contents: contents)
        try save(contents, as: picture)
        return picture
    }

    public func removeAll(except pictures: [Photo]) {
        let kept = Set(pictures.map(\.id))
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where !kept.contains(name) {
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
    }
}
