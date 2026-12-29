import Foundation
import Network
import Observation

/// The Apple TV's side: shows a code until a Mac is paired, then takes snapshots from that Mac.
@MainActor @Observable
public final class TVSession {
    public enum Phase: Equatable {
        case code(PairingCode, expires: Date)
        case joining
        case home
    }

    public private(set) var phase: Phase
    public private(set) var snapshot: Snapshot?
    public private(set) var isConnected = false
    /// Changes when a picture arrives, so that views look for its file again.
    public private(set) var picturesReceived = 0
    public let pictures: PictureStore
    /// Sent from the Mac to be shown right away.
    public var opening: SentLink?
    /// A window shared from the Mac.
    public private(set) var video: IncomingVideo?
    public private(set) var isRefreshing = false
    /// How the last refresh went. Goes away after a while.
    public private(set) var refreshResult: String?
    /// What just happened, oldest first. The first one is on the screen.
    public private(set) var news: [News] = []
    /// True after pairing, until the first screen has been left.
    public var isNew = false

    static let codeLifetime: TimeInterval = 5 * 60

    @ObservationIgnored private let keys: any KeyStore
    @ObservationIgnored private let cache: SnapshotCache
    @ObservationIgnored private let services: Services?
    @ObservationIgnored private let joinTimeout: Duration
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var link: Link?
    @ObservationIgnored private var failures = 0
    /// False until the Mac sent something, because what happened while the TV was off is not news.
    @ObservationIgnored private var isCurrent = false
    @ObservationIgnored private var refreshTimer: Task<Void, Never>?
    @ObservationIgnored private var sending: Task<Void, Never>?
    @ObservationIgnored private(set) var listener: Listener?

    /// Without services it listens but does not announce itself.
    public init(keys: any KeyStore, cache: SnapshotCache = .init(), pictures: PictureStore = .caches, services: Services?, joinTimeout: Duration = .seconds(30)) {
        self.keys = keys
        self.cache = cache
        self.pictures = pictures
        self.services = services
        self.joinTimeout = joinTimeout
        let isPaired = keys.load() != nil
        phase = isPaired ? .home : .joining
        snapshot = isPaired ? cache.load() : nil
    }

    public func start() {
        guard work == nil else { return }
        work = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                if let key = keys.load() { await serve(key) } else { await offerCode() }
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    public func stop() {
        work?.cancel()
        work = nil
        listener?.close()
        listener = nil
        link?.close()
        link = nil
        isConnected = false
        video = nil
        isCurrent = false
        news = []
    }

    public func dismiss(_ alert: News) { news.removeAll { $0.id == alert.id } }

    public func pairAgain() {
        stop()
        forget()
        start()
    }

    public func opened(_ sent: SentLink) {
        guard let link else { return }
        Task { try? await link.send(ToMac.opened(sent.id)) }
    }

    public func refresh(_ part: Refresh) {
        guard !isRefreshing else { return }
        guard let link else { return finishRefresh("Your Mac is away") }
        isRefreshing = true
        refreshResult = nil
        refreshTimer?.cancel()
        refreshTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(45))
            if !Task.isCancelled { self?.finishRefresh("Your Mac did not answer") }
        }
        Task { try? await link.send(ToMac.refresh(part)) }
    }

    /// Shown at once. The Mac answers with the events that are left.
    public func setCalendar(_ id: SharedCalendar.ID, isOn: Bool) {
        guard let link, let index = snapshot?.calendars?.firstIndex(where: { $0.id == id }) else { return }
        snapshot?.calendars?[index].isOn = isOn
        send(.calendar(id, isOn: isOn), over: link)
    }

    /// One after another, so that they arrive in the order they were asked for.
    private func send(_ message: ToMac, over link: Link) {
        let before = sending
        sending = Task {
            await before?.value
            try? await link.send(message)
        }
    }

    private func finishRefresh(_ result: String) {
        isRefreshing = false
        refreshResult = result
        refreshTimer?.cancel()
        refreshTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            if !Task.isCancelled { self?.refreshResult = nil }
        }
    }

    public func stopVideo() {
        guard let video else { return }
        self.video = nil
        guard let link else { return }
        Task { try? await link.send(ToMac.stopVideo(video.id)) }
    }

    private func forget() {
        keys.remove()
        cache.clear()
        pictures.removeAll(except: [])
        snapshot = nil
        opening = nil
        isNew = false
        phase = .joining
    }

    private func newCode() {
        phase = .code(.random(), expires: .now + Self.codeLifetime)
    }

    private func offerCode() async {
        guard let listener = try? Listener(service: services.map { .init(type: $0.pairing) }) else { return }
        self.listener = listener
        newCode()
        let renewal = Task { [weak self] in
            while case .code(_, let expires) = self?.phase {
                try await Task.sleep(for: .seconds(max(0.1, expires.timeIntervalSinceNow)))
                if case .code(_, let expires) = self?.phase, expires <= .now { self?.newCode() }
            }
        }
        defer {
            renewal.cancel()
            listener.close()
        }
        for await connection in listener.connections {
            guard !Task.isCancelled, case .code(let code, _) = phase else { connection.cancel(); return }
            let link = Link(connection)
            defer { link.close() }
            do {
                try await link.open()
                let key = try await withTimeout(.seconds(20)) { try await link.pair(as: .tv, code: code) }
                try keys.save(key)
                failures = 0
                phase = .joining
                isNew = true
                return
            } catch {
                if Task.isCancelled { return }
                newCode()
                failures += 1
                // Each attempt is one guess in a million. The wait keeps a program from making many.
                try? await Task.sleep(for: .seconds(min(30, 1 << min(failures - 1, 5))))
            }
        }
    }

    private func serve(_ key: PairingKey) async {
        guard let listener = try? Listener(key: key, service: services.map { .init(type: $0.paired) }) else { return }
        self.listener = listener
        // If the Mac never got the last pairing message, both sides have to start over.
        let deadline = phase == .joining ? Task { [weak self, joinTimeout] in
            try await Task.sleep(for: joinTimeout)
            guard let self, phase == .joining else { return }
            forget()
            listener.close()
        } : nil
        defer {
            deadline?.cancel()
            listener.close()
        }
        for await connection in listener.connections {
            Task { [weak self] in await self?.take(Link(connection)) }
        }
    }

    private func take(_ link: Link) async {
        guard (try? await link.open()) != nil, work != nil else { return link.close() }
        self.link?.close()
        self.link = link
        video = nil
        isConnected = true
        phase = .home
        while let message = try? await link.receive(ToTV.self, limit: ToTV.limit) {
            guard self.link === link else { break }
            switch message {
            case .snapshot(let snapshot):
                if isCurrent, let old = self.snapshot { news = Array((news + News.new(from: old, to: snapshot)).prefix(4)) }
                isCurrent = true
                self.snapshot = snapshot
                cache.save(snapshot)
                pictures.removeAll(except: snapshot.pictures)
                let missing = pictures.missing(from: snapshot.pictures)
                if !missing.isEmpty { try? await link.send(ToMac.wants(missing)) }
            case .picture(let picture, let contents):
                guard snapshot?.pictures.contains(picture) == true else { continue }
                if (try? pictures.save(contents, as: picture)) != nil { picturesReceived += 1 }
            case .open(let sent):
                if sent.target.hasValidID { opening = sent }
            case .videoStarted(let id):
                video = IncomingVideo(id: id)
            case .video(let frame):
                video?.show(frame)
            case .videoEnded(let id):
                if video?.id == id { video = nil }
            case .refreshed(let problem):
                if isRefreshing { finishRefresh(problem ?? "Updated") }
            }
        }
        link.close()
        if self.link === link {
            self.link = nil
            isConnected = false
            video = nil
            if isRefreshing { finishRefresh("Your Mac is away") }
        }
    }
}
