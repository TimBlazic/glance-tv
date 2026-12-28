import Foundation
import Network
import Security
import Synchronization

public enum LinkError: Error { case closed, timedOut, tooLarge, badMessage }

/// Whole messages over a connection: four bytes of length, then JSON.
final class Link: Sendable {
    private static let queue = DispatchQueue(label: "link")
    private let connection: NWConnection

    init(_ connection: NWConnection) { self.connection = connection }

    convenience init(to endpoint: NWEndpoint, key: PairingKey? = nil) {
        self.init(NWConnection(to: endpoint, using: .link(key: key)))
    }

    /// Returns once connected. With a key that means the other side has proved that it holds the same one.
    func open(timeout: Duration = .seconds(10)) async throws {
        try await withTimeout(timeout) { [connection] in
            let waiter = Mutex<CheckedContinuation<Void, any Error>?>(nil)
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    waiter.withLock { $0 = continuation }
                    connection.stateUpdateHandler = { state in
                        let result: Result<Void, any Error>
                        switch state {
                        case .ready: result = .success(())
                        case .failed(let error), .waiting(let error): result = .failure(error)
                        case .cancelled: result = .failure(LinkError.closed)
                        default: return
                        }
                        waiter.withLock { waiter in
                            waiter?.resume(with: result)
                            waiter = nil
                        }
                    }
                    connection.start(queue: Self.queue)
                }
            } onCancel: {
                connection.cancel()
            }
        }
    }

    func close() { connection.cancel() }

    func send(_ message: some Encodable) async throws {
        let body = try JSONEncoder().encode(message)
        let length = withUnsafeBytes(of: UInt32(body.count).bigEndian) { Data($0) }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            connection.send(content: length + body, completion: .contentProcessed { error in
                continuation.resume(with: error.map { .failure($0) } ?? .success(()))
            })
        }
    }

    func receive<Message: Decodable>(_ type: Message.Type, limit: Int) async throws -> Message {
        let length = try await read(4).reduce(0) { $0 << 8 | Int($1) }
        guard length > 0, length <= limit else { throw LinkError.tooLarge }
        guard let message = try? JSONDecoder().decode(type, from: try await read(length)) else { throw LinkError.badMessage }
        return message
    }

    private func read(_ count: Int) async throws -> Data {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                connection.receive(minimumIncompleteLength: count, maximumLength: count) { data, _, _, error in
                    if let data, data.count == count {
                        continuation.resume(returning: data)
                    } else {
                        continuation.resume(throwing: error ?? LinkError.closed)
                    }
                }
            }
        } onCancel: {
            connection.cancel()
        }
    }
}

final class Listener: Sendable {
    let connections: AsyncStream<NWConnection>
    private let listener: NWListener

    init(key: PairingKey? = nil, service: NWListener.Service?) throws {
        listener = try NWListener(using: .link(key: key))
        listener.service = service
        let (stream, incoming) = AsyncStream.makeStream(of: NWConnection.self, bufferingPolicy: .bufferingNewest(4))
        connections = stream
        listener.newConnectionHandler = { connection in
            if case .dropped(let dropped) = incoming.yield(connection) { dropped.cancel() }
        }
        listener.stateUpdateHandler = { state in
            switch state {
            case .failed, .cancelled: incoming.finish()
            default: break
            }
        }
        listener.start(queue: DispatchQueue(label: "listener"))
    }

    deinit { listener.cancel() }

    var port: NWEndpoint.Port? { listener.port.flatMap { $0 == .any ? nil : $0 } }

    func close() { listener.cancel() }
}

extension NWParameters {
    static func link(key: PairingKey?) -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 10
        tcp.keepaliveInterval = 5
        tcp.keepaliveCount = 3
        guard let key else { return NWParameters(tls: nil, tcp: tcp) }

        let tls = NWProtocolTLS.Options()
        let options = tls.securityProtocolOptions
        let secret = key.bytes.withUnsafeBytes { DispatchData(bytes: $0) }
        let identity = Data("glance".utf8).withUnsafeBytes { DispatchData(bytes: $0) }
        sec_protocol_options_add_pre_shared_key(options, secret as __DispatchData, identity as __DispatchData)
        sec_protocol_options_append_tls_ciphersuite(options, tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_256_GCM_SHA384))!)
        sec_protocol_options_set_min_tls_protocol_version(options, .TLSv12)
        return NWParameters(tls: tls, tcp: tcp)
    }
}

func withTimeout<Value: Sendable>(_ duration: Duration, _ work: @escaping @Sendable () async throws -> Value) async throws -> Value {
    try await withThrowingTaskGroup(of: Value.self) { group in
        group.addTask(operation: work)
        group.addTask {
            try await Task.sleep(for: duration)
            throw LinkError.timedOut
        }
        defer { group.cancelAll() }
        return try await group.next()!
    }
}
