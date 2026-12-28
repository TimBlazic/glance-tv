import Foundation

public enum Source<Value: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    case notConnected
    case connected(updated: Date, Value)

    public var value: Value? {
        if case .connected(_, let value) = self { value } else { nil }
    }
}

public struct Snapshot: Codable, Equatable, Sendable {
    public var made: Date
    public var firstName: String?
    public var agents: Source<Agents>
    public var usage: Source<[UsageMeter]>
    public var earnings: Source<Earnings>
    public var x: Source<XStats>
    public var calendar: Source<[CalendarEvent]>
    public var vision: Source<[Photo]>
    public var background: Source<Photo>

    public init(
        made: Date,
        firstName: String? = nil,
        agents: Source<Agents> = .notConnected,
        usage: Source<[UsageMeter]> = .notConnected,
        earnings: Source<Earnings> = .notConnected,
        x: Source<XStats> = .notConnected,
        calendar: Source<[CalendarEvent]> = .notConnected,
        vision: Source<[Photo]> = .notConnected,
        background: Source<Photo> = .notConnected
    ) {
        self.made = made
        self.firstName = firstName
        self.agents = agents
        self.usage = usage
        self.earnings = earnings
        self.x = x
        self.calendar = calendar
        self.vision = vision
        self.background = background
    }

    public var pictures: [Photo] {
        (vision.value ?? []) + [background.value].compactMap(\.self)
    }
}

public struct Agents: Codable, Equatable, Sendable {
    public struct Question: Codable, Equatable, Identifiable, Sendable {
        public var id: String
        public var text: String
        public var project: String
        public var tool: String
        public var asked: Date

        public init(id: String, text: String, project: String, tool: String, asked: Date) {
            self.id = id
            self.text = text
            self.project = project
            self.tool = tool
            self.asked = asked
        }
    }

    public var questions: [Question]
    public var working: Int

    public init(questions: [Question], working: Int) {
        self.questions = questions
        self.working = working
    }
}

public struct UsageMeter: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var percent: Int
    public var resets: Date?

    public init(id: String, name: String, percent: Int, resets: Date? = nil) {
        self.id = id
        self.name = name
        self.percent = percent
        self.resets = resets
    }
}

public struct Earnings: Codable, Equatable, Sendable {
    /// One amount per currency.
    public var month: [Money]
    public var recurring: [Money]

    public init(month: [Money], recurring: [Money]) {
        self.month = Money.totals(month)
        self.recurring = Money.totals(recurring)
    }
}

public struct XStats: Codable, Equatable, Sendable {
    public struct Day: Codable, Equatable, Sendable {
        public var date: Date
        public var followers: Int

        public init(date: Date, followers: Int) {
            self.date = date
            self.followers = followers
        }
    }

    public struct Post: Codable, Equatable, Identifiable, Sendable {
        public var id: String
        public var text: String
        public var date: Date
        public var views: Int
        public var likes: Int
        public var reposts: Int
        public var replies: Int

        public init(id: String, text: String, date: Date, views: Int, likes: Int, reposts: Int, replies: Int) {
            self.id = id
            self.text = text
            self.date = date
            self.views = views
            self.likes = likes
            self.reposts = reposts
            self.replies = replies
        }
    }

    public var followers: Int
    /// One count per day, oldest first.
    public var days: [Day]
    public var posts: [Post]

    public init(followers: Int, days: [Day] = [], posts: [Post] = []) {
        self.followers = followers
        self.days = days
        self.posts = posts
    }

    public var latestPosts: [Post] { posts.sorted { $0.date > $1.date } }
    public var bestPosts: [Post] { posts.sorted { ($0.views, $0.likes) > ($1.views, $1.likes) } }

    /// Nil until there is a count from about a week ago to compare with.
    public func newThisWeek(now: Date) -> Int? {
        let week: TimeInterval = 7 * 24 * 60 * 60
        guard let start = days.last(where: { now.timeIntervalSince($0.date) >= week }),
              now.timeIntervalSince(start.date) < 2 * week else { return nil }
        return followers - start.followers
    }
}

public struct CalendarEvent: Codable, Equatable, Identifiable, Sendable {
    public enum Origin: String, Codable, Sendable { case google, apple }

    public var id: String
    public var title: String
    public var start: Date
    public var isAllDay: Bool
    public var origin: Origin

    public init(id: String, title: String, start: Date, isAllDay: Bool = false, origin: Origin) {
        self.id = id
        self.title = title
        self.start = start
        self.isAllDay = isAllDay
        self.origin = origin
    }
}
