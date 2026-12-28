import Foundation
import Network
import Observation

public struct FoundTV: Equatable, Identifiable, Sendable {
    public let name: String
    let endpoint: NWEndpoint
    public var id: String { name }
}

/// The Mac's side: finds the Apple TV, pairs with it and pushes snapshots. It never listens.
@MainActor @Observable
public final class MacSession {
    public enum Problem: Equatable { case wrongCode, usedCode, noTV, noConnection, keychain }

    public private(set) var waitingTVs: [FoundTV] = []
    public private(set) var isPaired: Bool
    public private(set) var isConnected = false
    public private(set) var isPairing = false
    public private(set) var problem: Problem?
    /// The window that the TV shows now.
    public private(set) var video: OutgoingVideo?

    public var snapshot: Snapshot? {
        didSet { if snapshot != oldValue { push() } }
    }

    /// Called when something sent to the TV was opened there.
    @ObservationIgnored public var onOpened: (@MainActor (SentLink.ID) -> Void)?

    /// Called when the TV or a lost connection ended the shared window.
    @ObservationIgnored public var onVideoEnded: (@MainActor () -> Void)?

    /// Reads the sources again and returns what went wrong, if anything.
    @ObservationIgnored public var onRefresh: (@MainActor (Refresh) async -> String?)?

    @ObservationIgnored public var onCalendar: (@MainActor (_ id: SharedCalendar.ID, _ isOn: Bool) -> Void)?
    @ObservationIgnored private let keys: any KeyStore
    @ObservationIgnored private let find: @MainActor (_ paired: Bool) -> AsyncStream<[FoundTV]>
    @ObservationIgnored private let contents: @Sendable (Photo) async -> Data?
    @ObservationIgnored private var pairedTVs: [FoundTV] = []
    @ObservationIgnored private var tried: [PairingCode] = []
    @ObservationIgnored private var work: [Task<Void, Never>] = []
    @ObservationIgnored private var link: Link?

    public convenience init(keys: any KeyStore, services: Services, contents: @escaping @Sendable (Photo) async -> Data?) {
        self.init(keys: keys, find: { browse($0 ? services.paired : services.pairing) }, contents: contents)
    }

    init(keys: any KeyStore, find: @escaping @MainActor (Bool) -> AsyncStream<[FoundTV]>, contents: @escaping @Sendable (Photo) async -> Data?) {
        self.keys = keys
        self.find = find
        self.contents = contents
        isPaired = keys.load() != nil
    }

    public func start() {
        guard work.isEmpty else { return }
        work = [
            Task { [weak self, find] in for await found in find(false) { self?.waitingTVs = found } },
            Task { [weak self, find] in for await found in find(true) { self?.pairedTVs = found } },
            Task { [weak self] in
                while !Task.isCancelled {
                    await self?.connect()
                    try? await Task.sleep(for: .seconds(1))
                }
            },
        ]
    }

    public func stop() {
        work.forEach { $0.cancel() }
        work = []
        link?.close()
    }

    public func pair(with tv: FoundTV? = nil, code: PairingCode) async {
        guard !isPairing else { return }
        problem = nil
        guard let tv = tv ?? waitingTVs.first else { return problem = .noTV }
        // A false TV could learn one digit per attempt from somebody who types the same code again and again.
        guard !tried.contains(code) else { return problem = .usedCode }
        isPairing = true
        defer { isPairing = false }
        let link = Link(to: tv.endpoint)
        defer { link.close() }
        do {
            try await link.open()
            tried.append(code)
            let key = try await withTimeout(.seconds(20)) { try await link.pair(as: .mac, code: code) }
            try keys.save(key)
            isPaired = true
            tried = []
        } catch is PairingError {
            problem = .wrongCode
        } catch is KeychainError {
            problem = .keychain
        } catch {
            problem = .noConnection
        }
    }

    public func forget() {
        keys.remove()
        isPaired = false
        link?.close()
    }

    /// False when the TV is not there to show it.
    public func open(_ sent: SentLink) async -> Bool {
        guard let link else { return false }
        return (try? await link.send(ToTV.open(sent))) != nil
    }

    /// Nil when the TV is not there to show it.
    public func startVideo() -> OutgoingVideo? {
        guard let link else { return nil }
        stopVideo()
        let video = OutgoingVideo()
        self.video = video
        Task {
            try? await link.send(ToTV.videoStarted(video.id))
            for await frame in video.frames {
                try? await link.send(ToTV.video(frame))
                video.sentOne()
            }
            try? await link.send(ToTV.videoEnded(video.id))
        }
        return video
    }

    public func stopVideo() {
        video?.finish()
        video = nil
    }

    private func endVideo() {
        guard video != nil else { return }
        stopVideo()
        onVideoEnded?()
    }

    private func connect() async {
        guard isPaired, let key = keys.load() else { return }
        for tv in pairedTVs {
            let link = Link(to: tv.endpoint, key: key)
            defer { link.close() }
            guard (try? await link.open()) != nil, isPaired, !Task.isCancelled else { continue }
            self.link = link
            isConnected = true
            push()
            while let message = try? await link.receive(ToMac.self, limit: ToMac.limit) {
                switch message {
                case .wants(let pictures):
                    for picture in pictures where snapshot?.pictures.contains(picture) == true {
                        if let data = await contents(picture) { try? await link.send(ToTV.picture(picture, data)) }
                    }
                case .opened(let id):
                    onOpened?(id)
                case .stopVideo(let id):
                    if video?.id == id { endVideo() }
                case .calendar(let id, let isOn):
                    onCalendar?(id, isOn)
                case .refresh(let part):
                    // Not awaited here, so that other messages still get through.
                    Task { try? await link.send(ToTV.refreshed(await onRefresh?(part))) }
                }
            }
            self.link = nil
            isConnected = false
            endVideo()
            return
        }
    }

    private func push() {
        guard let link, let snapshot else { return }
        Task { try? await link.send(ToTV.snapshot(snapshot)) }
    }
}

private func browse(_ type: String) -> AsyncStream<[FoundTV]> {
    AsyncStream { found in
        let browser = NWBrowser(for: .bonjour(type: type, domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { results, _ in
            found.yield(results.compactMap {
                guard case .service(let name, _, _, _) = $0.endpoint else { return nil }
                return FoundTV(name: name, endpoint: $0.endpoint)
            }.sorted { $0.name < $1.name })
        }
        found.onTermination = { _ in browser.cancel() }
        browser.start(queue: DispatchQueue(label: "browser"))
    }
}
