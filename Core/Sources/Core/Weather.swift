import Foundation

public struct Weather: Codable, Equatable, Sendable {
    public var celsius: Double
    public var read: Date

    public init(celsius: Double, read: Date) {
        self.celsius = celsius
        self.read = read
    }

    /// Nil when it is too old to be true.
    public func text(now: Date = .now, isFahrenheit: Bool = Locale.current.measurementSystem == .us) -> String? {
        guard now.timeIntervalSince(read) < 2 * 3_600 else { return nil }
        return "\(Int((isFahrenheit ? celsius * 9 / 5 + 32 : celsius).rounded()))°"
    }
}
