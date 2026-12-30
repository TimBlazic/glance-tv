import Core
import EventKit
import Feeds
import SwiftUI

/// Reads every connected source and keeps the TV up to date.
@MainActor @Observable
final class Dashboard {
    enum Page: String { case sources, limits, calendars, stripe, x, weather, code, goals, look, phone, home }

    struct Choices: Codable {
        var firstName: String?
        var usesClaude = false
        /// Optional, because choices saved by an older version do not have it.
        var usesLimits: Bool?
        var usesGrok: Bool?
        var usesGitHub: Bool?
        var place: WeatherPlace?
        var usesCalendar = false
        /// Optional like the one above. What is not in it is shown, also a calendar that was just added.
        var hiddenCalendars: Set<String>?
        /// Nil for the standard one.
        var home: HomeLayout?
        var vision: Vision?
        var background: Photo?
        var sent: [SentLink] = []
        /// A bookmark of the folder that links from the iPhone arrive in.
        var linkFolder: Data?
    }

    let session: MacSession
    let share: WindowShare
    var page: Page
    private(set) var choices: Choices { didSet { save() } }
    private(set) var hasStripe: Bool
    private(set) var hasX: Bool
    /// Everything that was read. The TV gets it without the parts that are turned off.
    private(set) var snapshot = Snapshot(made: .now)
    /// With the full names of accounts, which only this Mac shows.
    var calendars: [SharedCalendar] = []
    var xSpending: XSpending?
    private(set) var isSending = false
    private(set) var linkFolderProblem: String?
    private(set) var isRefreshing = false
    private(set) var planLimits: (updated: Date, meters: [UsageMeter])?
    /// What keeps the limits from showing up, if the person can do something about it.
    private(set) var limitsProblem: String?
    private(set) var grokMeter: UsageMeter?
    /// Only the person can solve it.
    private(set) var needsClaudeSignIn = false

    @ObservationIgnored private let keychain: Keychain
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let pictures: PictureStore
    @ObservationIgnored private let claude: ClaudeFeed
    @ObservationIgnored private let usage: ClaudeUsage
    @ObservationIgnored private let grok: GrokUsage
    @ObservationIgnored private let gitHub = GitHubFeed()
    @ObservationIgnored private let weather = WeatherFeed()
    @ObservationIgnored private var weatherAsked: Date?
    @ObservationIgnored private var claudeReading: ClaudeFeed.Reading?
    @ObservationIgnored private let calendar = CalendarFeed()
    @ObservationIgnored private var stripe: StripeFeed?
    @ObservationIgnored private var x: XFeed?
    @ObservationIgnored private var work: [Task<Void, Never>] = []

    init(folder: URL, keychain: Keychain, claude: ClaudeFeed = ClaudeFeed(), usage: ClaudeUsage? = nil, grok: GrokUsage = GrokUsage()) {
        self.folder = folder
        self.keychain = keychain
        self.claude = claude
        self.grok = grok
        self.usage = usage ?? ClaudeUsage(folder: folder.appending(path: "Empty"), file: folder.appending(path: "limits.json"))
        let pictures = PictureStore(folder: folder.appending(path: "Pictures"))
        self.pictures = pictures
        session = MacSession(
            keys: keychain, services: Services(name: Bundle.main.serviceName),
            contents: { picture in pictures.url(for: picture).flatMap { try? Data(contentsOf: $0) } }
        )
        share = WindowShare(session)
        page = session.isPaired ? .goals : .sources
        let saved = try? JSONDecoder().decode(Choices.self, from: Data(contentsOf: folder.appending(path: "choices.json")))
        choices = saved ?? Choices(firstName: NSFullUserName().split(separator: " ").first.map(String.init))
        let stripeKey = keychain.read("stripe").flatMap { String(data: $0, encoding: .utf8) }
        let xAccount = keychain.read("x").flatMap { try? JSONDecoder().decode(XAccount.self, from: $0) }
        // Older versions kept four keys there that X is about to retire.
        if xAccount == nil { keychain.remove("x") }
        hasStripe = stripeKey != nil
        hasX = xAccount != nil
        stripe = stripeKey.map { StripeFeed(key: $0) }
        x = xAccount.map { XFeed(account: $0, file: xFile) }
        session.snapshot = snapshot
        session.onOpened = { [weak self] id in self?.markOpened(id) }
        session.onRefresh = { [weak self] part in await self?.refresh(part) }
        session.onCalendar = { [weak self] in self?.setCalendar($0, isOn: $1) }
        publishChoices()
    }

    private var xFile: URL { folder.appending(path: "x.json") }
    var hasClaudeCode: Bool { claude.isAvailable }
    var hasGrokBot: Bool { grok.isAvailable }

    func start() {
        guard work.isEmpty else { return }
        session.start()
        func every(_ time: Duration, _ read: @escaping @MainActor (Dashboard) async -> Void) -> Task<Void, Never> {
            Task { [weak self] in
                while !Task.isCancelled, let dashboard = self {
                    await read(dashboard)
                    try? await Task.sleep(for: time)
                }
            }
        }
        work = [
            every(.seconds(10)) { await $0.readClaude() },
            // Nobody looks at the limits while the TV is off, so they are read when it comes back.
            every(.seconds(10)) { if $0.session.isConnected { await $0.readLimits() } },
            every(.seconds(60)) { $0.readGrok() },
            every(.seconds(60)) { $0.readCalendar() },
            every(.seconds(5)) { await $0.readLinkFolder() },
            every(.seconds(300)) { await $0.readPulls() },
            every(.seconds(30)) { if $0.session.isConnected { await $0.readWeather() } },
            every(.seconds(120)) { await $0.readStripe() },
            // The feed itself asks X only once a day, and once more when a month begins.
            every(.seconds(1_800)) { await $0.readX() },
            Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged).map({ _ in }) { self?.readCalendar() }
            },
        ]
    }

    /// Reads again without waiting for the next turn. Returns the first thing that went wrong.
    @discardableResult
    func refresh(_ part: Refresh) async -> String? {
        guard !isRefreshing else { return nil }
        isRefreshing = true
        defer { isRefreshing = false }
        guard part == .all else {
            await readX(isAsked: true)
            return snapshot.x.problem
        }
        calendar.refresh()
        let wait = hasLimits ? await usage.wait() : nil
        async let claude: Void = readLimits(isAsked: true)
        async let stripe: Void = readStripe()
        async let x: Void = readX(isAsked: true)
        async let pulls: Void = readPulls()
        async let weather: Void = readWeather(isAsked: true)
        _ = await (claude, stripe, x, pulls, weather)
        readGrok()
        readCalendar()
        let shown = snapshot.forHome
        return shown.earnings.problem ?? shown.x.problem ?? shown.calendar.problem ?? wait.map { "Claude can be asked again at \(Self.clock($0))" }
    }

    func change(_ edit: (inout Snapshot) -> Void) {
        var new = snapshot
        edit(&new)
        new.updateGoals()
        guard new != snapshot else { return }
        new.made = .now
        snapshot = new
        let shown = new.forHome
        // What only a turned-off part would show is not worth a message.
        var sent = session.snapshot
        sent?.made = shown.made
        if sent != shown { session.snapshot = shown }
    }

    private func save() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? JSONEncoder().encode(choices).write(to: folder.appending(path: "choices.json"), options: .atomic)
        publishChoices()
    }

    private func publishChoices() {
        let name = choices.firstName?.trimmingCharacters(in: .whitespaces) ?? ""
        change {
            $0.firstName = name.isEmpty ? nil : String(name.prefix(20))
            $0.home = choices.home
            $0.vision = choices.vision.map { .connected(updated: .now, $0) } ?? .notConnected
            $0.ownBackground = choices.background
            $0.sent = choices.sent
        }
    }

    // MARK: Claude

    func setClaude(_ isOn: Bool) async {
        choices.usesClaude = isOn
        await readClaude()
    }

    var hasLimits: Bool { choices.usesLimits ?? false }

    func setLimits(_ isOn: Bool) async {
        choices.usesLimits = isOn
        planLimits = nil
        limitsProblem = nil
        needsClaudeSignIn = false
        if isOn {
            await readLimits(isAsked: true)
        } else {
            await usage.forget()
            await readClaude()
        }
    }

    func readLimits(isAsked: Bool = false) async {
        guard hasLimits else { return }
        if planLimits == nil, let saved = await usage.saved(), hasLimits {
            planLimits = (saved.read, saved.meters)
            showUsage()
        }
        guard let reading = await usage.read(isAsked: isAsked), hasLimits else { return }
        if case .limits(let meters, let read) = reading { planLimits = (read, meters) }
        if reading == .signedOut { planLimits = nil }
        needsClaudeSignIn = [.signedOut, .missing].contains(reading)
        limitsProblem = switch reading {
        case .signedOut: "Claude Code is not signed in on your Mac"
        case .missing: "Claude Code was not found on your Mac"
        case .refused(let next): "Claude is busy, asking again at \(Self.clock(next))"
        case .noAnswer: "Claude Code did not answer, asking again soon"
        case .limits: nil
        }
        showUsage()
    }

    private static func clock(_ date: Date) -> String { date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute().locale(Locale(identifier: "en_GB"))) }

    var usesGrok: Bool { choices.usesGrok ?? false }

    func setGrok(_ isOn: Bool) {
        choices.usesGrok = isOn
        readGrok()
    }

    private func readGrok() {
        let meter = usesGrok ? grok.read() : nil
        guard meter != grokMeter else { return }
        grokMeter = meter
        showUsage()
    }

    /// Connected, but there is no number to show.
    var isWaitingForLimits: Bool { hasLimits && planLimits?.meters.isEmpty ?? true }

    private func readClaude() async {
        claudeReading = choices.usesClaude ? await claude.read() : nil
        showUsage()
    }

    /// The first reading of a week of transcripts can take minutes, and the limits do not wait for it.
    private func showUsage() {
        let reading = claudeReading, isOn = choices.usesClaude, now = Date.now
        planLimits?.meters.removeAll { $0.resets.map { $0 <= now } ?? false }
        let meters = hasLimits ? planLimits : nil, isWaiting = isWaitingForLimits
        let problem = limitsProblem ?? "Waiting for your Claude limits"
        change {
            if !isOn {
                $0.agents = .notConnected
            } else if let reading {
                // The time alone is not worth a message every ten seconds.
                if $0.agents.value != reading.agents || now.timeIntervalSince($0.agents.updated ?? .distantPast) > 60 {
                    $0.agents = .connected(updated: now, reading.agents)
                }
            }
            if reading != nil || hasLimits || grokMeter != nil {
                let usage = Usage(meters: (meters?.meters ?? []) + [grokMeter].compactMap(\.self), projects: reading?.projects ?? [])
                // Limits are as old as the last answer from Claude Code. Without them only the shares count, and those are fresh.
                if isWaiting {
                    if $0.usage.value != usage || $0.usage.problem != problem { $0.usage = .failing(problem, updated: now, usage) }
                } else if let updated = meters?.updated {
                    $0.usage = .connected(updated: updated, usage)
                } else if $0.usage.value != usage || now.timeIntervalSince($0.usage.updated ?? .distantPast) > 60 {
                    $0.usage = .connected(updated: now, usage)
                }
            } else {
                $0.usage = .notConnected
            }
        }
    }

    // MARK: Calendar

    var isCalendarRefused: Bool { calendar.isRefused }

    func connectCalendar() async {
        choices.usesCalendar = await calendar.ask()
        readCalendar()
    }

    func disconnectCalendar() {
        choices.usesCalendar = false
        readCalendar()
    }

    func setCalendar(_ id: SharedCalendar.ID, isOn: Bool) {
        guard let index = calendars.firstIndex(where: { $0.id == id }) else { return }
        calendars[index].isOn = isOn
        var hidden = choices.hiddenCalendars ?? []
        if isOn { hidden.remove(id) } else { hidden.insert(id) }
        choices.hiddenCalendars = hidden
        readCalendar()
    }

    private func readCalendar() {
        let isOn = choices.usesCalendar, canRead = isOn && calendar.isAllowed
        if canRead { calendars = calendar.calendars(off: choices.hiddenCalendars ?? []) } else if !isOn { calendars = [] }
        let shown = calendars.forTV, events = canRead ? calendar.read(shown) : nil
        change {
            $0.calendars = isOn ? shown : nil
            if let events {
                $0.calendar = .connected(updated: .now, events)
            } else {
                $0.calendar = isOn ? $0.calendar.failed("Calendar access was turned off") : .notConnected
            }
        }
    }

    // MARK: Stripe

    /// Keeps the key only when Stripe accepts it.
    func connectStripe(_ key: String) async -> String? {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard StripeFeed.accepts(key) else { return "This is not a restricted key. It has to start with rk_live_ or rk_test_." }
        let feed = StripeFeed(key: key)
        do {
            let earnings = try await feed.read()
            try keychain.write(Data(key.utf8), "stripe")
            stripe = feed
            hasStripe = true
            change { $0.earnings = .connected(updated: .now, earnings) }
            return nil
        } catch let error as FeedError {
            return Self.explain(error)
        } catch {
            return "The key could not be saved to your Keychain."
        }
    }

    private static func explain(_ error: FeedError) -> String {
        error == .offline ? "No internet connection. Try again when you are online." : error.message + "."
    }

    func disconnectStripe() {
        keychain.remove("stripe")
        stripe = nil
        hasStripe = false
        change { $0.earnings = .notConnected }
    }

    private func readStripe() async {
        guard let feed = stripe else { return }
        let result: Result<Earnings, any Error>
        do { result = .success(try await feed.read()) } catch { result = .failure(error) }
        guard feed === stripe else { return }
        change {
            switch result {
            case .success(let earnings): $0.earnings = .connected(updated: .now, earnings)
            case .failure(let error): $0.earnings = $0.earnings.failed((error as? FeedError)?.message ?? "Stripe sent something unexpected")
            }
        }
    }

    // MARK: X

    /// Keeps the token only when X accepts it.
    func connectX(name: String, token: String) async -> String? {
        guard let account = XAccount(name: name, token: token) else { return "Type your X username, like in x.com/username." }
        guard !account.token.isEmpty else { return "Paste the Bearer Token too." }
        let feed = XFeed(account: account, file: xFile)
        do {
            let stats = try await feed.connect()
            try keychain.write(JSONEncoder().encode(account), "x")
            x = feed
            hasX = true
            xSpending = await feed.spending()
            change { $0.x = stats }
            return nil
        } catch let error as FeedError {
            return Self.explain(error)
        } catch {
            return "The token could not be saved to your Keychain."
        }
    }

    func disconnectX() {
        keychain.remove("x")
        x = nil
        hasX = false
        xSpending = nil
        change { $0.x = .notConnected }
    }

    private func readX(isAsked: Bool = false) async {
        guard let feed = x else { return }
        let stats = isAsked ? await feed.refresh() : await feed.read(), spending = await feed.spending()
        guard feed === x else { return }
        xSpending = spending
        change { $0.x = stats }
    }

    // MARK: GitHub

    var usesGitHub: Bool { choices.usesGitHub ?? false }
    var hasGitHubCLI: Bool { gitHub.isAvailable }

    func setGitHub(_ isOn: Bool) async {
        choices.usesGitHub = isOn
        if isOn { await readPulls() } else { change { $0.pulls = nil } }
    }

    private func readPulls() async {
        guard usesGitHub else { return }
        let result: Result<[PullRequest], any Error>
        do { result = .success(try await gitHub.read()) } catch { result = .failure(error) }
        guard usesGitHub else { return }
        change {
            switch result {
            case .success(let pulls): $0.pulls = .connected(updated: .now, pulls)
            case .failure(let error): $0.pulls = ($0.pulls ?? .notConnected).failed((error as? FeedError)?.message ?? "GitHub did not answer")
            }
        }
    }

    // MARK: Weather

    func places(_ name: String) async throws -> [WeatherPlace] { try await weather.places(name) }

    func setPlace(_ place: WeatherPlace?) async {
        choices.place = place
        change { $0.weather = nil }
        await readWeather(isAsked: true)
    }

    /// Open-Meteo has a new number every 15 minutes.
    private func readWeather(isAsked: Bool = false) async {
        guard let place = choices.place, isAsked || weatherAsked.map({ Date.now.timeIntervalSince($0) >= 900 }) ?? true else { return }
        weatherAsked = .now
        guard let read = try? await weather.read(place), choices.place == place else { return }
        change { $0.weather = read }
    }

    // MARK: Home

    var home: HomeLayout {
        get { choices.home ?? .standard }
        set { choices.home = newValue == .standard ? nil : newValue }
    }

    // MARK: Pictures

    var goals: [Vision.Goal] {
        get { choices.vision?.goals ?? [] }
        set { choices.vision = newValue.isEmpty ? nil : Vision(year: visionYear, goals: newValue) }
    }

    var visionYear: Int {
        get { choices.vision?.year ?? Calendar.current.component(.year, from: .now) }
        set { choices.vision?.year = newValue }
    }

    var firstName: String {
        get { choices.firstName ?? "" }
        set { choices.firstName = newValue }
    }

    static let mostGoals = 5

    func addGoal(_ data: Data) async {
        guard goals.count < Self.mostGoals, let picture = await keep(data) else { return }
        goals.append(.init(picture: picture))
    }

    func setBackground(_ data: Data) async {
        guard let picture = await keep(data) else { return }
        choices.background = picture
        tidy()
    }

    func removeBackground() {
        choices.background = nil
        tidy()
    }

    func removeGoal(_ id: Vision.Goal.ID) {
        goals.removeAll { $0.id == id }
        tidy()
    }

    func url(_ picture: Photo?) -> URL? { picture.flatMap(pictures.url) }

    private func keep(_ data: Data) async -> Photo? {
        await Task.detached { [pictures] in PictureFile.prepare(data).flatMap { try? pictures.add($0) } }.value
    }

    private func tidy() { pictures.removeAll(except: snapshot.pictures) }

    // MARK: Links

    /// Returns what to tell the person, or nil when the TV shows it now.
    func send(_ text: String, plays: Bool, sender: String = "Mac") async -> String? {
        guard let target = SentLink.Target(text) else { return "That is not a link to a YouTube video or to Apple Music." }
        isSending = true
        defer { isSending = false }
        let details = await LinkDetails.find(text, target)
        let picture = details.picture.flatMap { try? pictures.add($0) }
        let link = SentLink(target: target, title: details.title, detail: details.detail, picture: picture, sender: sender, sent: .now)
        choices.sent = Array(([link] + choices.sent.filter { $0.target != target }).prefix(12))
        tidy()
        guard plays else { return "Kept for later on your Apple TV." }
        return await play(link)
    }

    func play(_ link: SentLink) async -> String? {
        await session.open(link) ? nil : "Open \(Bundle.main.appName) on your Apple TV. The link waits there."
    }

    func remove(_ link: SentLink) {
        choices.sent.removeAll { $0.id == link.id }
        tidy()
    }

    var linkFolder: URL? { choices.linkFolder.flatMap(Self.resolve)?.url }

    func setLinkFolder(_ url: URL) {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        do {
            choices.linkFolder = try url.bookmarkData(options: .withSecurityScope)
            linkFolderProblem = nil
        } catch {
            linkFolderProblem = "That folder could not be used. Pick another one."
        }
    }

    func removeLinkFolder() {
        choices.linkFolder = nil
        linkFolderProblem = nil
    }

    private nonisolated static func resolve(_ bookmark: Data) -> (url: URL, isStale: Bool)? {
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI], bookmarkDataIsStale: &isStale) else { return nil }
        return (url, isStale)
    }

    private func readLinkFolder() async {
        guard let bookmark = choices.linkFolder else { return }
        let found = await Task.detached { () -> (links: [String], fresh: Data?)? in
            guard let (url, isStale) = Self.resolve(bookmark) else { return nil }
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            guard let links = try? LinkFolder(url).take() else { return nil }
            return (links, isStale ? try? url.bookmarkData(options: .withSecurityScope) : nil)
        }.value
        if choices.linkFolder == bookmark {
            if let fresh = found?.fresh { choices.linkFolder = fresh }
            linkFolderProblem = found == nil ? "The folder cannot be read. Pick it again." : nil
        }
        for link in found?.links ?? [] { _ = await send(link, plays: true, sender: "iPhone") }
    }

    private func markOpened(_ id: SentLink.ID) {
        guard let index = choices.sent.firstIndex(where: { $0.id == id }) else { return }
        choices.sent[index].opened = .now
    }
}
