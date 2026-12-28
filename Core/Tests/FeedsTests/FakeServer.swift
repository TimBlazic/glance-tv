import Foundation
import Synchronization
@testable import Feeds

/// Answers by path and remembers what was asked.
final class FakeServer: Sendable {
    typealias Answer = @Sendable (URLComponents) -> (Int, Any)
    private let answers: [String: Answer]
    private let seen = Mutex<[URLRequest]>([])

    init(_ answers: [String: Answer]) { self.answers = answers }

    var requests: [URLRequest] { seen.withLock { $0 } }

    var fetch: Fetch {
        { request in
            self.seen.withLock { $0.append(request) }
            let parts = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!
            let (status, body) = self.answers[parts.path]?(parts) ?? (404, [String: Any]())
            let data = try body as? Data ?? JSONSerialization.data(withJSONObject: body)
            return (data, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }
}

extension URLComponents {
    func value(_ name: String) -> String? { queryItems?.first { $0.name == name }?.value }
}
