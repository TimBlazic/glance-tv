import Foundation

public struct Money: Codable, Equatable, Hashable, Sendable {
    /// In the currency's smallest unit: cents for EUR, whole yen for JPY.
    public var minorUnits: Int
    public var currency: String

    public init(minorUnits: Int, currency: String) {
        self.minorUnits = minorUnits
        self.currency = currency.uppercased()
    }

    /// Adds amounts of the same currency and keeps different currencies apart, in order of first appearance.
    public static func totals(_ amounts: [Money]) -> [Money] {
        amounts.reduce(into: []) { totals, money in
            if let index = totals.firstIndex(where: { $0.currency == money.currency }) {
                totals[index].minorUnits += money.minorUnits
            } else {
                totals.append(money)
            }
        }
    }

    public static func digits(of currency: String) -> Int {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency
        return formatter.maximumFractionDigits
    }

    /// The amount without cents, such as €4,210.
    public func formatted(locale: Locale = Locale(identifier: "en_US")) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .currency
        formatter.currencyCode = currency
        let amount = Decimal(minorUnits) / pow(10, Self.digits(of: currency))
        formatter.maximumFractionDigits = 0
        return formatter.string(from: amount as NSDecimalNumber) ?? "\(amount) \(currency)"
    }
}
