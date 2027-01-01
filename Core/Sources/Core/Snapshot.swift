import Foundation

public enum Source<Value: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    case notConnected
    case connected(updated: Date, Value)
    /// Connected before, but the last read did not work. Keeps what was read last.
    case failing(String, updated: Date?, Value?)

    public var value: Value? {
        switch self {
        case .notConnected: nil
        case .connected(_, let value): value
        case .failing(_, _, let value): value
        }
    }

    public var updated: Date? {
        switch self {
        case .notConnected: nil
        case .connected(let updated, _): updated
        case .failing(_, let updated, _): updated
        }
    }

    public var problem: String? {
        if case .failing(let problem, _, _) = self { problem } else { nil }
    }

    public func failed(_ problem: String) -> Source { .failing(problem, updated: updated, value) }
}

public struct Snapshot: Codable, Equatable, Sendable {
    public var made: Date
    public var firstName: String?
    public var agents: Source<Agents>
    public var usage: Source<Usage>
    public var earnings: Source<Earnings>
    public var x: Source<XStats>
    public var calendar: Source<[CalendarEvent]>
    /// The calendars to choose from. Their events are already chosen on the Mac.
    public var calendars: [SharedCalendar]?
    /// Nil when it is not connected.
    public var pulls: Source<[PullRequest]>?
    public var weather: Weather?
    /// Nil for the standard one.
    public var home: HomeLayout?
    public var vision: Source<Vision>
    /// The person's own background, chosen on the Mac.
    public var ownBackground: Photo?
    public var sent: [SentLink]

    public init(
        made: Date,
        firstName: String? = nil,
        agents: Source<Agents> = .notConnected,
        usage: Source<Usage> = .notConnected,
        earnings: Source<Earnings> = .notConnected,
        x: Source<XStats> = .notConnected,
        calendar: Source<[CalendarEvent]> = .notConnected,
        vision: Source<Vision> = .notConnected,
        ownBackground: Photo? = nil,
        sent: [SentLink] = []
    ) {
        self.made = made
        self.firstName = firstName
        self.agents = agents
        self.usage = usage
        self.earnings = earnings
        self.x = x
        self.calendar = calendar
        self.vision = vision
        self.ownBackground = ownBackground
        self.sent = sent
    }

    public var pictures: [Photo] {
        (vision.value?.goals ?? []).map(\.picture) + [ownBackground].compactMap(\.self) + sent.compactMap(\.picture)
    }
}

public struct Agents: Codable, Equatable, Sendable {
    public struct Step: Codable, Equatable, Sendable {
        public var time: Date
        public var text: String

        public init(time: Date, text: String) {
            self.time = time
            self.text = text
        }
    }

    public struct Question: Codable, Equatable, Identifiable, Sendable {
        public var id: String
        public var text: String
        public var context: String?
        public var project: String
        public var tool: String
        public var asked: Date
        public var steps: [Step]
        /// True when the agent only went quiet, so nobody knows that it is waiting.
        public var isGuess: Bool

        public init(id: String, text: String, context: String? = nil, project: String, tool: String, asked: Date, steps: [Step] = [], isGuess: Bool = false) {
            self.id = id
            self.text = text
            self.context = context
            self.project = project
            self.tool = tool
            self.asked = asked
            self.steps = steps
            self.isGuess = isGuess
        }
    }

    public struct Job: Codable, Equatable, Identifiable, Sendable {
        public var id: String
        public var project: String
        public var text: String
        /// When it started, or when it finished for a finished one.
        public var time: Date

        public init(id: String, project: String, text: String, time: Date) {
            self.id = id
            self.project = project
            self.text = text
            self.time = time
        }
    }

    public var questions: [Question]
    public var running: [Job]
    public var finished: [Job]

    public init(questions: [Question], running: [Job] = [], finished: [Job] = []) {
        self.questions = questions
        self.running = running
        self.finished = finished
    }
}

public struct Usage: Codable, Equatable, Sendable {
    public struct Share: Codable, Equatable, Identifiable, Sendable {
        public var project: String
        public var tool: String
        public var percent: Int
        public var id: String { project }

        public init(project: String, tool: String, percent: Int) {
            self.project = project
            self.tool = tool
            self.percent = percent
        }
    }

    public var meters: [UsageMeter]
    public var projects: [Share]

    public init(meters: [UsageMeter], projects: [Share] = []) {
        self.meters = meters
        self.projects = projects
    }

    public var tools: [String] {
        meters.reduce(into: []) { if !$0.contains($1.tool) { $0.append($1.tool) } }
    }

    public func meter(_ tool: String, _ window: UsageMeter.Window) -> UsageMeter? {
        meters.first { $0.tool == tool && $0.window == window }
    }
}

public struct UsageMeter: Codable, Equatable, Identifiable, Sendable {
    public enum Window: String, Codable, Sendable { case fiveHours, week }

    public var tool: String
    public var window: Window
    public var percent: Int
    public var resets: Date?
    /// Only when it differs from the time of the rest.
    public var read: Date?

    public init(tool: String, window: Window, percent: Int, resets: Date? = nil, read: Date? = nil) {
        self.tool = tool
        self.window = window
        self.percent = min(100, max(0, percent))
        self.resets = resets
        self.read = read
    }

    public var id: String { "\(tool) \(window.rawValue)" }
    public var name: String { window == .week ? tool : "\(tool) 5h" }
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
        /// When these numbers were read. Older posts keep their last ones.
        public var read: Date?

        public init(id: String, text: String, date: Date, views: Int, likes: Int, reposts: Int, replies: Int, read: Date? = nil) {
            self.id = id
            self.text = text
            self.date = date
            self.views = views
            self.likes = likes
            self.reposts = reposts
            self.replies = replies
            self.read = read
        }
    }

    /// Views, up to the last reading, of the posts published in the last 30 days.
    public struct Recent: Codable, Equatable, Sendable {
        public static let days = 30

        public var views: Int
        public var posts: Int
        public var updated: Date

        public init(views: Int, posts: Int, updated: Date) {
            self.views = views
            self.posts = posts
            self.updated = updated
        }

        /// The first of the days, which ends with today.
        public static func start(now: Date, calendar: Calendar = .current) -> Date {
            calendar.date(byAdding: .day, value: 1 - days, to: calendar.startOfDay(for: now))!
        }
    }

    public var name: String
    public var handle: String
    public var followers: Int
    /// Nil until all 30 days were read for the first time. To show it, take `recent(now:)`.
    public var recent: Recent?
    /// One count per day, oldest first.
    public var days: [Day]
    public var posts: [Post]

    public init(name: String, handle: String, followers: Int, days: [Day] = [], posts: [Post] = [], recent: Recent? = nil) {
        self.name = name
        self.handle = handle
        self.followers = followers
        self.days = days
        self.posts = posts
        self.recent = recent
    }

    /// Nil when it is too old to speak of the last 30 days.
    public func recent(now: Date) -> Recent? { recent.flatMap { now.timeIntervalSince($0.updated) < 7 * 86_400 ? $0 : nil } }

    public var latestPosts: [Post] { posts.sorted { $0.date > $1.date } }

    public func bestPosts(since start: Date) -> [Post] {
        posts.filter { $0.date >= start }.sorted { ($0.views, $0.likes) > ($1.views, $1.likes) }
    }

    /// Nil until there is a count from about a week ago to compare with.
    public func newThisWeek(now: Date) -> Int? {
        let week: TimeInterval = 7 * 24 * 60 * 60
        guard let start = days.last(where: { now.timeIntervalSince($0.date) >= week }),
              now.timeIntervalSince(start.date) < 2 * week else { return nil }
        return followers - start.followers
    }

    /// The change from each stored day to the next.
    public var changes: [(date: Date, new: Int)] {
        zip(days, days.dropFirst()).map { ($1.date, $1.followers - $0.followers) }
    }
}

public struct CalendarEvent: Codable, Equatable, Identifiable, Sendable {
    public enum Origin: String, Codable, Sendable { case google, apple, other }

    public var id: String
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var origin: Origin
    public var place: String?
    /// The name of the calendar it is in.
    public var calendar: String?
    public var notes: String?

    public init(
        id: String, title: String, start: Date, end: Date? = nil, isAllDay: Bool = false, origin: Origin,
        place: String? = nil, calendar: String? = nil, notes: String? = nil
    ) {
        self.id = id
        self.title = title
        self.start = start
        self.end = max(start, end ?? start)
        self.isAllDay = isAllDay
        self.origin = origin
        self.place = place
        self.calendar = calendar
        self.notes = notes
    }
}

public struct Vision: Codable, Equatable, Sendable {
    public struct Goal: Codable, Equatable, Identifiable, Sendable {
        public var id: UUID
        public var picture: Photo
        public var title: String
        public var note: String
        public var done: Int
        /// Zero when the goal has no steps to count.
        public var total: Int
        /// Counts instead of the steps when it is set.
        public var live: LiveGoal?

        public init(id: UUID = UUID(), picture: Photo, title: String = "", note: String = "", done: Int = 0, total: Int = 0, live: LiveGoal? = nil) {
            self.id = id
            self.picture = picture
            self.title = title
            self.note = note
            self.done = done
            self.total = total
            self.live = live
        }
    }

    public var year: Int
    public var goals: [Goal]

    public init(year: Int, goals: [Goal]) {
        self.year = year
        self.goals = goals
    }
}
