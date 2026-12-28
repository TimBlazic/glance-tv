import CryptoKit
import Foundation

public struct PairingCode: Equatable, Sendable {
    public static let length = 6
    let digits: [UInt8]

    public init?(_ text: String) {
        let digits = text.utf8.filter { $0 != 32 }.map { $0 &- 48 }
        guard digits.count == Self.length, digits.allSatisfy({ $0 < 10 }) else { return nil }
        self.digits = digits
    }

    private init(digits: [UInt8]) { self.digits = digits }

    public static func random() -> PairingCode {
        PairingCode(digits: (0..<length).map { _ in UInt8.random(in: 0...9) })
    }

    public var text: String { digits.map(String.init).joined() }
}

public struct PairingKey: Equatable, Sendable {
    let bytes: Data

    init?(bytes: Data) {
        guard bytes.count == 32 else { return nil }
        self.bytes = bytes
    }
}

enum PairingMessage: Codable, Equatable, Sendable {
    case publicKey(Data)
    case commitment(round: Int, Data)
    case nonce(round: Int, Data)
    case confirmation(Data)
    case refused
}

public enum PairingError: Error, Equatable {
    case wrongCode
    case unexpectedMessage
    case usedCode
}

/// Proves that both sides know the same six digits, the way Bluetooth does it for a typed passkey.
///
/// Each round commits to one digit before either side reveals its nonce. Somebody in the middle has to guess
/// every digit live, and a recording holds nothing to try codes against that would still be worth knowing,
/// because the keys are ephemeral and a code is used once.
struct Pairing {
    enum Role: UInt8 { case mac = 1, tv = 2 }

    struct Step {
        var reply: PairingMessage?
        var key: PairingKey?
    }

    private enum Waiting: Equatable {
        case publicKey, commitment(Int), nonce(Int), confirmation, nothing
    }

    private let role: Role
    private let code: PairingCode
    private let privateKey = Curve25519.KeyAgreement.PrivateKey()
    private var peerKey = Data()
    private var peerCommitment = Data()
    private var nonce = Data()
    private var transcript = SHA256()
    private var waiting = Waiting.publicKey

    init(role: Role, code: PairingCode) {
        self.role = role
        self.code = code
    }

    private var peer: Role { role == .mac ? .tv : .mac }
    private var ownKey: Data { privateKey.publicKey.rawRepresentation }
    private var keys: Data { role == .mac ? ownKey + peerKey : peerKey + ownKey }

    /// The Mac speaks first.
    func opening() -> PairingMessage? { role == .mac ? .publicKey(ownKey) : nil }

    mutating func receive(_ message: PairingMessage) throws -> Step {
        if message == .refused { throw PairingError.wrongCode }
        switch (waiting, message) {
        case (.publicKey, .publicKey(let key)):
            guard key.count == 32, key != ownKey else { throw PairingError.unexpectedMessage }
            peerKey = key
            transcript.update(data: Data("glance pairing 1".utf8) + keys)
            waiting = .commitment(0)
            return Step(reply: role == .mac ? commit(round: 0) : .publicKey(ownKey))

        case (.commitment(let expected), .commitment(let round, let commitment)):
            guard round == expected, commitment.count == 32 else { throw PairingError.unexpectedMessage }
            peerCommitment = commitment
            waiting = .nonce(round)
            if role == .tv { return Step(reply: commit(round: round)) }
            return Step(reply: .nonce(round: round, nonce))

        case (.nonce(let expected), .nonce(let round, let peerNonce)):
            guard round == expected, peerNonce.count == 32 else { throw PairingError.unexpectedMessage }
            let proof = proofInput(role: peer, round: round)
            guard HMAC<SHA256>.isValidAuthenticationCode(peerCommitment, authenticating: proof, using: SymmetricKey(data: peerNonce)) else {
                throw PairingError.wrongCode
            }
            transcript.update(data: role == .mac ? nonce + peerNonce : peerNonce + nonce)
            let isLast = round == PairingCode.length - 1
            waiting = isLast ? .confirmation : .commitment(round + 1)
            if role == .tv { return Step(reply: .nonce(round: round, nonce)) }
            return Step(reply: isLast ? .confirmation(try confirmation(from: role)) : commit(round: round + 1))

        case (.confirmation, .confirmation(let code)):
            guard HMAC<SHA256>.isValidAuthenticationCode(code, authenticating: Data(), using: try derive("confirm", peer.rawValue)) else {
                throw PairingError.wrongCode
            }
            waiting = .nothing
            let key = PairingKey(bytes: try derive("key", 0).withUnsafeBytes { Data($0) })
            return Step(reply: role == .tv ? .confirmation(try confirmation(from: role)) : nil, key: key)

        default:
            throw PairingError.unexpectedMessage
        }
    }

    private mutating func commit(round: Int) -> PairingMessage {
        nonce = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        let code = HMAC<SHA256>.authenticationCode(for: proofInput(role: role, round: round), using: SymmetricKey(data: nonce))
        return .commitment(round: round, Data(code))
    }

    private func proofInput(role: Role, round: Int) -> Data {
        keys + [role.rawValue, UInt8(round), code.digits[round]]
    }

    private func confirmation(from role: Role) throws -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: Data(), using: try derive("confirm", role.rawValue)))
    }

    private func derive(_ purpose: String, _ role: UInt8) throws -> SymmetricKey {
        try privateKey
            .sharedSecretFromKeyAgreement(with: .init(rawRepresentation: peerKey))
            .hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(transcript.finalize()), sharedInfo: Data(purpose.utf8) + [role], outputByteCount: 32)
    }
}

extension Link {
    func pair(as role: Pairing.Role, code: PairingCode) async throws -> PairingKey {
        var pairing = Pairing(role: role, code: code)
        do {
            if let opening = pairing.opening() { try await send(opening) }
            while true {
                let step = try pairing.receive(try await receive(PairingMessage.self, limit: 1_000))
                if let reply = step.reply { try await send(reply) }
                if let key = step.key { return key }
            }
        } catch let error as PairingError {
            try? await send(PairingMessage.refused)
            throw error
        }
    }
}
