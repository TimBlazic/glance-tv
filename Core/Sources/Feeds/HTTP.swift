import Foundation

public typealias Fetch = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

public enum FeedError: Error, Equatable {
    case refused(String)
    case offline

    public var message: String {
        switch self {
        case .refused(let reason): reason
        case .offline: "No internet connection"
        }
    }
}

public enum HTTP {
    /// Keeps no cookies and no cache on disk.
    public static let fetch: Fetch = { request in
        do {
            let (data, response) = try await session.data(for: request)
            guard let response = response as? HTTPURLResponse else { throw FeedError.offline }
            return (data, response)
        } catch is URLError {
            throw FeedError.offline
        }
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        return URLSession(configuration: configuration)
    }()
}
