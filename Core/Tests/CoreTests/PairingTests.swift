import Foundation
import Testing
@testable import Core

@Suite struct PairingTests {
    private let code = PairingCode("482915")!

    /// Runs both sides, letting `change` alter each message on its way.
    private func run(mac macCode: PairingCode, tv tvCode: PairingCode, change: (PairingMessage) -> PairingMessage = { $0 }) throws -> (mac: PairingKey?, tv: PairingKey?, sent: [PairingMessage]) {
        var mac = Pairing(role: .mac, code: macCode), tv = Pairing(role: .tv, code: tvCode)
        var macKey: PairingKey?, tvKey: PairingKey?, sent: [PairingMessage] = []
        var next = mac.opening(), toTV = true
        while let message = next {
            sent.append(message)
            let step = toTV ? try tv.receive(change(message)) : try mac.receive(change(message))
            if toTV { tvKey = step.key ?? tvKey } else { macKey = step.key ?? macKey }
            next = step.reply
            toTV.toggle()
        }
        return (macKey, tvKey, sent)
    }

    @Test func sameCodeGivesSameKey() throws {
        let first = try run(mac: code, tv: code), second = try run(mac: code, tv: code)
        #expect(first.mac != nil)
        #expect(first.mac == first.tv)
        #expect(first.mac != second.mac)
    }

    @Test(arguments: 0..<6) func oneWrongDigitFails(position: Int) throws {
        var digits = Array("482915")
        digits[position] = digits[position] == "0" ? "1" : "0"
        #expect(throws: PairingError.wrongCode) { try run(mac: PairingCode(String(digits))!, tv: code) }
    }

    @Test func wrongDigitStopsBeforeTheNextOneIsUsed() throws {
        var rounds: [Int] = []
        _ = try? run(mac: PairingCode("400000")!, tv: code) { message in
            if case .commitment(let round, _) = message { rounds.append(round) }
            return message
        }
        #expect(rounds.max() == 1)
    }

    @Test(arguments: [true, false]) func changedPublicKeyFails(fromMac: Bool) throws {
        var keysSeen = 0
        #expect(throws: PairingError.wrongCode) {
            try run(mac: code, tv: code) { message in
                guard case .publicKey = message else { return message }
                keysSeen += 1
                guard (keysSeen == 1) == fromMac else { return message }
                return Pairing(role: .mac, code: code).opening()!
            }
        }
    }

    @Test func ownPublicKeySentBackFails() throws {
        var mac = Pairing(role: .mac, code: code)
        #expect(throws: PairingError.unexpectedMessage) { try mac.receive(mac.opening()!) }
    }

    @Test func recordedMessagesFailAgainstANewAttempt() throws {
        let recorded = try run(mac: code, tv: code).sent
        var tv = Pairing(role: .tv, code: code)
        #expect(throws: PairingError.wrongCode) {
            for message in recorded.enumerated().filter({ $0.offset.isMultiple(of: 2) }).map(\.element) {
                _ = try tv.receive(message)
            }
        }
    }

    @Test func repeatedMessageFails() throws {
        var mac = Pairing(role: .mac, code: code), tv = Pairing(role: .tv, code: code)
        let commitment = try mac.receive(tv.receive(mac.opening()!).reply!).reply!
        _ = try tv.receive(commitment)
        #expect(throws: PairingError.unexpectedMessage) { try tv.receive(commitment) }
    }

    @Test func changedConfirmationFails() throws {
        #expect(throws: PairingError.wrongCode) {
            try run(mac: code, tv: code) { if case .confirmation = $0 { .confirmation(Data(count: 32)) } else { $0 } }
        }
    }

    @Test func codesAreSixDigits() {
        #expect(PairingCode("482 915") == code)
        #expect(PairingCode("48291") == nil)
        #expect(PairingCode("48291a") == nil)
        #expect(PairingCode.random().text.count == 6)
    }
}
