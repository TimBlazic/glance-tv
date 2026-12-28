import Core
import Foundation

/// The title and picture of a link, from the public pages that YouTube and Apple offer for that.
public struct LinkDetails: Sendable {
    public var title: String
    public var detail: String
    public var picture: Data?

    public static func find(_ text: String, _ target: SentLink.Target, fetch: Fetch = HTTP.fetch) async -> LinkDetails {
        switch target {
        case .video(let id):
            let page = await json("https://www.youtube.com/oembed", ["format": "json", "url": "https://www.youtube.com/watch?v=\(id)"], fetch)
            var picture = await picture("https://i.ytimg.com/vi/\(id)/maxresdefault.jpg", fetch)
            if picture == nil { picture = await Self.picture("https://i.ytimg.com/vi/\(id)/hqdefault.jpg", fetch) }
            return LinkDetails(title: page?.title.string ?? "YouTube video", detail: page?.author_name.string ?? "YouTube", picture: picture)
        case .playlist:
            return LinkDetails(title: "Playlist", detail: "Apple Music", picture: nil)
        case .song(let id), .album(let id):
            let country = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines))?.pathComponents.dropFirst().first ?? "us"
            let found = await json("https://itunes.apple.com/lookup", ["id": id, "country": country], fetch)?.results.list.first
            let cover = found?.artworkUrl100.string?.replacing("100x100", with: "1000x1000")
            return await LinkDetails(
                title: found?.trackName.string ?? found?.collectionName.string ?? "Apple Music",
                detail: found?.artistName.string ?? "Apple Music", picture: cover.asyncMap { await picture($0, fetch) }
            )
        }
    }

    private static func json(_ address: String, _ query: [String: String], _ fetch: Fetch) async -> JSON? {
        guard let url = URL(string: address)?.appending(queryItems: query.map { URLQueryItem(name: $0, value: $1) }) else { return nil }
        return await data(url, fetch).flatMap(JSON.init(data:))
    }

    private static func picture(_ address: String, _ fetch: Fetch) async -> Data? {
        guard let url = URL(string: address), url.scheme == "https", let host = url.host(),
              host == "i.ytimg.com" || host.hasSuffix(".mzstatic.com") else { return nil }
        return await data(url, fetch).flatMap { PictureFile.prepare($0) }
    }

    private static func data(_ url: URL, _ fetch: Fetch) async -> Data? {
        guard let (data, response) = try? await fetch(URLRequest(url: url)), response.statusCode == 200 else { return nil }
        return data
    }
}

private extension Optional where Wrapped: Sendable {
    func asyncMap<T: Sendable>(_ transform: (Wrapped) async -> T?) async -> T? {
        if let self { await transform(self) } else { nil }
    }
}
