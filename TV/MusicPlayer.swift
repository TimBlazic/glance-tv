import Core
import MusicKit
import SwiftUI

/// Plays with the Apple Music account of the Apple TV. Nothing goes through the Mac.
@MainActor @Observable final class MusicPlayer {
    enum State: Equatable { case idle, loading, ready, failed(String) }

    private(set) var state = State.idle
    private(set) var current: SentLink.ID?

    var isAllowed: Bool { MusicAuthorization.currentStatus == .authorized }

    func play(_ link: SentLink) async {
        current = link.id
        state = .loading
        guard await MusicAuthorization.request() == .authorized else {
            state = .failed("Allow Apple Music for this app in the Apple TV settings.")
            return
        }
        do {
            let player = ApplicationMusicPlayer.shared
            let id = MusicItemID(link.target.id)
            switch link.target {
            case .song: player.queue = [try await first(MusicCatalogResourceRequest<Song>(matching: \.id, equalTo: id))]
            case .album: player.queue = [try await first(MusicCatalogResourceRequest<Album>(matching: \.id, equalTo: id))]
            case .playlist: player.queue = [try await first(MusicCatalogResourceRequest<Playlist>(matching: \.id, equalTo: id))]
            case .video: return
            }
            try await player.play()
            if current == link.id { state = .ready }
        } catch {
            if current == link.id { state = .failed("Apple Music could not play this. Check that this Apple TV is signed in to Apple Music.") }
        }
    }

    private func first<Item: MusicItem & Decodable>(_ request: MusicCatalogResourceRequest<Item>) async throws -> Item {
        guard let item = try await request.response().items.first else { throw CancellationError() }
        return item
    }

    func toggle() async {
        let player = ApplicationMusicPlayer.shared
        if player.state.playbackStatus == .playing { player.pause() } else { try? await player.play() }
    }

    func next() async { try? await ApplicationMusicPlayer.shared.skipToNextEntry() }
    func previous() async { try? await ApplicationMusicPlayer.shared.skipToPreviousEntry() }
}
