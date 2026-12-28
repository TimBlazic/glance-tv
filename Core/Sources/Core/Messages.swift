import Foundation

enum ToTV: Codable, Sendable {
    static let limit = 12_000_000

    case snapshot(Snapshot)
    case picture(Photo, Data)
    case open(SentLink)
    case videoStarted(UUID)
    case video(VideoFrame)
    case videoEnded(UUID)
    /// The answer to refresh, with what went wrong, if anything.
    case refreshed(String?)
}

enum ToMac: Codable, Sendable {
    static let limit = 100_000

    case wants([Photo])
    case opened(SentLink.ID)
    case stopVideo(UUID)
    case refresh(Refresh)
    case calendar(SharedCalendar.ID, isOn: Bool)
}

/// What the person asked to be read again.
public enum Refresh: String, Codable, Sendable { case all, x }

/// The Bonjour names, built from one name in the app's configuration.
public struct Services: Sendable {
    let pairing: String
    let paired: String

    public init(name: String) {
        pairing = "_\(name)-pair._tcp"
        paired = "_\(name)._tcp"
    }
}
