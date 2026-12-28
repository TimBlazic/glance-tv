import Foundation
import Security

@MainActor
public protocol KeyStore {
    func load() -> PairingKey?
    func save(_ key: PairingKey) throws
    func remove()
}

public struct KeychainError: Error { public let status: OSStatus }

/// Everything secret the app keeps, one item per account name.
public struct Keychain: KeyStore, Sendable {
    private let service: String

    public init(service: String) { self.service = service }

    private func query(_ account: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }

    public func read(_ account: String) -> Data? {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query(account).merging([kSecReturnData: true]) { $1 } as CFDictionary, &result)
        return status == errSecSuccess ? result as? Data : nil
    }

    public func write(_ secret: Data, _ account: String) throws {
        remove(account)
        let item = query(account).merging([
            kSecValueData: secret,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]) { $1 }
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    public func remove(_ account: String) { SecItemDelete(query(account) as CFDictionary) }

    public func load() -> PairingKey? { read("pairing").flatMap(PairingKey.init(bytes:)) }
    public func save(_ key: PairingKey) throws { try write(key.bytes, "pairing") }
    public func remove() { remove("pairing") }
}
