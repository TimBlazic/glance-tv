import Foundation

/// A calendar on the Mac, and whether its events are shown.
public struct SharedCalendar: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public var name: String
    public var account: String
    /// Red, green and blue, one byte each.
    public var color: Int
    public var isOn: Bool

    public init(id: String, name: String, account: String, color: Int, isOn: Bool = true) {
        self.id = id
        self.name = name
        self.account = account
        self.color = color
        self.isOn = isOn
    }
}

extension [SharedCalendar] {
    /// Without email addresses, because anybody in the room can read the TV.
    public var forTV: [SharedCalendar] {
        var short: [String: String] = [:]
        func hidden(_ text: String) -> String {
            text.replacing(/[^\s@<>()]+@([^\s@<>()]+)/) { match in
                let address = match.output.0.lowercased()
                if let known = short[address] { return known }
                let service = switch match.output.1.lowercased() {
                case "gmail.com", "googlemail.com": "Gmail"
                case "icloud.com", "me.com", "mac.com": "iCloud"
                case let domain: domain
                }
                let count = short.values.count { $0 == service || $0.hasPrefix("\(service) ") }
                short[address] = count == 0 ? service : "\(service) \(count + 1)"
                return short[address]!
            }
        }
        return map { calendar in
            var calendar = calendar
            calendar.account = hidden(calendar.account)
            calendar.name = hidden(calendar.name)
            return calendar
        }
    }

    public var isAllOff: Bool { !isEmpty && !contains(where: \.isOn) }

    /// By account, in the order they come.
    public var byAccount: [(account: String, calendars: [SharedCalendar])] {
        reduce(into: []) { groups, calendar in
            if let index = groups.firstIndex(where: { $0.account == calendar.account }) { groups[index].calendars.append(calendar) } else { groups.append((calendar.account, [calendar])) }
        }
    }
}
