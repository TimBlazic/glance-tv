import Foundation

/// Loose reading of JSON whose shape other programs decide.
@dynamicMemberLookup
struct JSON: @unchecked Sendable {
    let raw: Any?

    init(_ raw: Any?) { self.raw = raw is NSNull ? nil : raw }
    init?(data: Data) {
        guard let raw = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) else { return nil }
        self.init(raw)
    }

    subscript(dynamicMember key: String) -> JSON { self[key] }
    subscript(key: String) -> JSON { JSON((raw as? [String: Any])?[key]) }

    var exists: Bool { raw != nil }
    var string: String? { raw as? String }
    var number: Double? { (raw as? NSNumber)?.doubleValue }
    var int: Int? { (raw as? NSNumber)?.intValue }
    var bool: Bool { (raw as? NSNumber)?.boolValue ?? false }
    var array: [JSON]? { (raw as? [Any])?.map(JSON.init) }
    var list: [JSON] { array ?? [] }

    /// Seconds since 1970, or an ISO 8601 text.
    var date: Date? {
        if let number { return Date(timeIntervalSince1970: number) }
        guard let string else { return nil }
        return (try? Date(string, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))) ?? (try? Date(string, strategy: .iso8601))
    }
}
