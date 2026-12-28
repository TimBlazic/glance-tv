import Foundation
import Security

@MainActor
public protocol KeyStore {
    func load() -> PairingKey?
    func save(_ key: PairingKey) throws
    func remove()
}

public struct KeychainError: Error { public let status: OSStatus }

public struct Keychain: KeyStore {
    private let query: [CFString: Any]

    public init(service: String) {
        query = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "pairing"]
    }

    public func load() -> PairingKey? {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query.merging([kSecReturnData: true]) { $1 } as CFDictionary, &result)
        guard status == errSecSuccess, let bytes = result as? Data else { return nil }
        return PairingKey(bytes: bytes)
    }

    public func save(_ key: PairingKey) throws {
        remove()
        let item = query.merging([
            kSecValueData: key.bytes,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]) { $1 }
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    public func remove() { SecItemDelete(query as CFDictionary) }
}
