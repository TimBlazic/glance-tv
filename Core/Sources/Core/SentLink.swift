import Foundation

/// A YouTube or Apple Music link that somebody sent to the TV.
public struct SentLink: Codable, Equatable, Identifiable, Sendable {
    public enum Target: Codable, Equatable, Sendable {
        case video(String)
        case song(String)
        case album(String)
        case playlist(String)

        public init?(_ text: String) {
            guard let parts = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
                  parts.scheme == "https" || parts.scheme == "http",
                  let host = parts.host?.lowercased() else { return nil }
            let path = parts.percentEncodedPath.split(separator: "/").map(String.init)
            func query(_ name: String) -> String? { parts.queryItems?.first { $0.name == name }?.value }

            let found: Target?
            switch host {
            case "youtu.be":
                found = path.first.map(Target.video)
            case "youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com":
                found = switch path.first {
                case "watch": query("v").map(Target.video)
                case "shorts", "live", "embed": path.dropFirst().first.map(Target.video)
                default: nil
                }
            case "music.apple.com":
                if let song = query("i") {
                    found = .song(song)
                } else if let id = path.last, path.count >= 3 {
                    found = switch path[1] {
                    case "album": .album(id)
                    case "song": .song(id)
                    case "playlist": .playlist(id)
                    default: nil
                    }
                } else {
                    found = nil
                }
            default: found = nil
            }
            guard let found, found.hasValidID else { return nil }
            self = found
        }

        public var id: String {
            switch self {
            case .video(let id), .song(let id), .album(let id), .playlist(let id): id
            }
        }

        public var isMusic: Bool { if case .video = self { false } else { true } }

        /// Ids become part of addresses.
        public var hasValidID: Bool {
            (1...80).contains(id.utf8.count) && id.contains { $0 != "." } && id.unicodeScalars.allSatisfy { ("a"..."z") ~= $0 || ("A"..."Z") ~= $0 || ("0"..."9") ~= $0 || "-_.".unicodeScalars.contains($0) }
        }
    }

    public var id: UUID
    public var target: Target
    public var title: String
    public var detail: String
    public var picture: Photo?
    public var sender: String
    public var sent: Date
    public var opened: Date?

    public init(id: UUID = UUID(), target: Target, title: String, detail: String = "", picture: Photo? = nil, sender: String, sent: Date, opened: Date? = nil) {
        self.id = id
        self.target = target
        self.title = title
        self.detail = detail
        self.picture = picture
        self.sender = sender
        self.sent = sent
        self.opened = opened
    }
}
