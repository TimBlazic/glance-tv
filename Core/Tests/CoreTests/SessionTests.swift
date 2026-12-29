import CoreMedia
import Foundation
import Network
import Testing
@testable import Core

@MainActor final class MemoryKeys: KeyStore {
    var key: PairingKey?
    init(_ key: PairingKey? = nil) { self.key = key }
    func load() -> PairingKey? { key }
    func save(_ key: PairingKey) { self.key = key }
    func remove() { key = nil }
}

@MainActor @Suite(.timeLimit(.minutes(1))) final class SessionTests {
    private let defaults: UserDefaults
    private let suite = "tests-\(UUID().uuidString)"
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let tvKeys = MemoryKeys(), macKeys = MemoryKeys()
    private let picture = Data("picture".utf8)

    init() { defaults = UserDefaults(suiteName: suite)! }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    private func makeTV(joinTimeout: Duration = .seconds(30)) -> TVSession {
        TVSession(keys: tvKeys, cache: SnapshotCache(defaults: defaults), pictures: PictureStore(folder: folder), services: nil, joinTimeout: joinTimeout)
    }

    private func makeMac(for tv: TVSession) -> MacSession {
        let picture = picture
        return MacSession(keys: macKeys, find: { paired in
            AsyncStream { found in
                let task = Task { @MainActor in
                    while !Task.isCancelled {
                        let isRight = paired == (tv.phase == .home || tv.phase == .joining)
                        found.yield(isRight ? tv.listener?.port.map { [FoundTV(name: "TV", endpoint: .hostPort(host: "127.0.0.1", port: $0))] } ?? [] : [])
                        try? await Task.sleep(for: .milliseconds(20))
                    }
                }
                found.onTermination = { _ in task.cancel() }
            }
        }, contents: { $0 == Photo(contents: picture) ? picture : nil })
    }

    private func wait(_ what: Comment, until condition: () -> Bool) async throws {
        for _ in 0..<1000 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        try #require(condition(), what)
    }

    private func code(on tv: TVSession) -> PairingCode? {
        if case .code(let code, _) = tv.phase { code } else { nil }
    }

    @Test func pairsAndShowsSnapshotAndPicture() async throws {
        let tv = makeTV(), mac = makeMac(for: tv)
        let snapshot = Snapshot(made: .now, vision: .connected(updated: .now, Vision(year: 2030, goals: [.init(picture: Photo(contents: picture))])))
        mac.snapshot = snapshot
        tv.start(); mac.start()
        defer { tv.stop(); mac.stop() }
        try await wait("Mac sees the TV") { !mac.waitingTVs.isEmpty && code(on: tv) != nil }
        await mac.pair(code: try #require(code(on: tv)))
        #expect(mac.problem == nil)
        try await wait("snapshot arrives") { tv.snapshot == snapshot && tv.phase == .home }
        #expect(tvKeys.key == macKeys.key)
        try await wait("picture arrives") { tv.pictures.url(for: Photo(contents: picture)) != nil }

        mac.snapshot = Snapshot(made: .now, firstName: "Ana")
        try await wait("change arrives") { tv.snapshot?.firstName == "Ana" }

        let sent = SentLink(target: .video("abc"), title: "A film", sender: "Mac", sent: .now)
        var opened: SentLink.ID?
        mac.onOpened = { opened = $0 }
        #expect(await mac.open(sent))
        try await wait("link arrives") { tv.opening == sent }
        tv.opened(sent)
        try await wait("Mac hears that it was opened") { opened == sent.id }

        mac.stop()
        #expect(await !mac.open(sent))
        try await wait("TV notices") { !tv.isConnected }
        #expect(tv.snapshot?.firstName == "Ana")
        #expect(makeTV().snapshot?.firstName == "Ana")
    }

    @Test func alertsOnlyWhatHappensWhileItIsOpen() async throws {
        let key = try #require(PairingKey(bytes: Data(repeating: 1, count: 32)))
        tvKeys.key = key
        macKeys.key = key
        func asking(_ texts: String...) -> Snapshot {
            Snapshot(made: .now, agents: .connected(updated: .now, Agents(questions: texts.map { .init(id: $0, text: $0, project: "shop", tool: "Claude", asked: .now) })))
        }
        SnapshotCache(defaults: defaults).save(asking())
        let tv = makeTV(), mac = makeMac(for: tv)
        mac.snapshot = asking("Before?")
        tv.start(); mac.start()
        defer { tv.stop(); mac.stop() }
        try await wait("first snapshot") { tv.snapshot == mac.snapshot }
        #expect(tv.news.isEmpty)
        mac.snapshot = asking("Before?", "Now?")
        try await wait("alert") { tv.news.count == 1 }
        tv.dismiss(try #require(tv.news.first))
        #expect(tv.news.isEmpty)
    }

    @Test func sharesAWindowWhileDataKeepsArriving() async throws {
        let key = try #require(PairingKey(bytes: Data(repeating: 1, count: 32)))
        tvKeys.key = key
        macKeys.key = key
        let tv = makeTV(), mac = makeMac(for: tv)
        #expect(mac.startVideo() == nil)
        mac.snapshot = Snapshot(made: .now)
        tv.start(); mac.start()
        defer { tv.stop(); mac.stop() }
        try await wait("connected") { mac.isConnected && tv.isConnected }

        let video = try #require(mac.startVideo())
        var sent = 0
        let start = ContinuousClock.now
        for index in 0..<60 {
            if try video.add(TestPicture.make(index), time: CMTime(value: CMTimeValue(index), timescale: 30)) { sent += 1 }
            if index == 30 { mac.snapshot = Snapshot(made: .now, firstName: "Ana") }
            if index == 45 { #expect(tv.snapshot?.firstName == "Ana") }
            try await Task.sleep(until: start + .milliseconds(33 * (index + 1)))
        }
        try await wait("all frames arrive") { tv.video?.framesShown == sent }
        #expect(sent >= 50)

        var ended = 0
        mac.onVideoEnded = { ended += 1 }
        tv.stopVideo()
        #expect(tv.video == nil)
        try await wait("Mac stops") { mac.video == nil }
        #expect(ended == 1)

        _ = try #require(mac.startVideo())
        try await wait("shared again") { tv.video != nil }
        mac.stopVideo()
        try await wait("TV closes it") { tv.video == nil }
        #expect(ended == 1 && mac.isConnected)

        _ = try #require(mac.startVideo())
        try await wait("shared once more") { tv.video != nil }
        tv.stop()
        try await wait("a lost connection ends it") { mac.video == nil }
        #expect(ended == 2 && tv.video == nil)
    }

    @Test func choosesCalendarsOnTheMac() async throws {
        let key = try #require(PairingKey(bytes: Data(repeating: 1, count: 32)))
        tvKeys.key = key
        macKeys.key = key
        let tv = makeTV(), mac = makeMac(for: tv)
        var snapshot = Snapshot(made: .now)
        snapshot.calendars = [SharedCalendar(id: "a", name: "Work", account: "iCloud", color: 1), SharedCalendar(id: "b", name: "Home", account: "iCloud", color: 2)]
        mac.snapshot = snapshot
        var asked: [String] = []
        mac.onCalendar = { asked.append("\($0) \($1)") }
        tv.start(); mac.start()
        defer { tv.stop(); mac.stop() }
        try await wait("list") { tv.snapshot?.calendars?.count == 2 }
        tv.setCalendar("b", isOn: false)
        tv.setCalendar("not there", isOn: false)
        #expect(tv.snapshot?.calendars?.map(\.isOn) == [true, false])
        tv.setCalendar("b", isOn: true)
        try await wait("asked") { asked.count == 2 }
        #expect(asked == ["b false", "b true"])
    }

    @Test func refreshesWhenTheTVAsks() async throws {
        let key = try #require(PairingKey(bytes: Data(repeating: 1, count: 32)))
        tvKeys.key = key
        macKeys.key = key
        let tv = makeTV(), mac = makeMac(for: tv)
        tv.refresh(.all)
        #expect(tv.refreshResult == "Your Mac is away" && !tv.isRefreshing)
        var asked: [Refresh] = []
        mac.onRefresh = { part in
            asked.append(part)
            try? await Task.sleep(for: .milliseconds(100))
            return part == .x ? "No internet connection" : nil
        }
        tv.start(); mac.start()
        defer { tv.stop(); mac.stop() }
        try await wait("connected") { mac.isConnected && tv.isConnected }
        tv.refresh(.all)
        tv.refresh(.x)
        #expect(tv.isRefreshing)
        try await wait("answered") { !tv.isRefreshing }
        #expect(tv.refreshResult == "Updated" && asked == [.all])
        tv.refresh(.x)
        try await wait("answered again") { !tv.isRefreshing }
        #expect(tv.refreshResult == "No internet connection" && asked == [.all, .x])
    }

    @Test func wrongCodeIsRefusedAndReplaced() async throws {
        let tv = makeTV(), mac = makeMac(for: tv)
        tv.start(); mac.start()
        defer { tv.stop(); mac.stop() }
        try await wait("Mac sees the TV") { !mac.waitingTVs.isEmpty && code(on: tv) != nil }
        let shown = try #require(code(on: tv))
        let wrong = PairingCode(shown.text == "000000" ? "111111" : "000000")!
        await mac.pair(code: wrong)
        #expect(mac.problem == .wrongCode)
        #expect(tvKeys.key == nil && macKeys.key == nil)
        try await wait("new code") { code(on: tv) != shown }
        await mac.pair(code: wrong)
        #expect(mac.problem == .usedCode)
        try await wait("Mac still sees the TV") { !mac.waitingTVs.isEmpty }
        await mac.pair(code: try #require(code(on: tv)))
        #expect(mac.problem == nil && mac.isPaired)
    }

    @Test func startsOverWhenTheMacNeverComesBack() async throws {
        let tv = makeTV(joinTimeout: .milliseconds(200)), mac = makeMac(for: tv)
        tv.start(); mac.start()
        defer { tv.stop() }
        try await wait("Mac sees the TV") { !mac.waitingTVs.isEmpty && code(on: tv) != nil }
        mac.stop()
        await mac.pair(code: try #require(code(on: tv)))
        #expect(tvKeys.key != nil)
        try await wait("code again") { code(on: tv) != nil && tvKeys.key == nil }
    }

    @Test func strangersAreRefused() async throws {
        let key = try #require(PairingKey(bytes: Data(repeating: 1, count: 32)))
        let other = try #require(PairingKey(bytes: Data(repeating: 2, count: 32)))
        tvKeys.key = key
        let tv = makeTV()
        tv.start()
        defer { tv.stop() }
        try await wait("listening") { tv.listener?.port != nil }
        let endpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: try #require(tv.listener?.port))

        await #expect(throws: (any Error).self) { try await Link(to: endpoint, key: other).open(timeout: .seconds(3)) }

        let plain = Link(to: endpoint)
        try? await plain.open(timeout: .seconds(3))
        try? await plain.send(ToTV.snapshot(Snapshot(made: .now, firstName: "Stranger")))
        await #expect(throws: (any Error).self) { try await withTimeout(.seconds(3)) { try await plain.receive(ToMac.self, limit: 1_000) } }
        #expect(tv.snapshot == nil && !tv.isConnected)

        let right = Link(to: endpoint, key: key)
        try await right.open()
        try await right.send(ToTV.snapshot(Snapshot(made: .now, firstName: "Ana")))
        try await wait("the paired one gets in") { tv.snapshot?.firstName == "Ana" }
        right.close()
    }

    @Test func oversizedMessageIsRefused() async throws {
        let listener = try Listener(service: nil)
        defer { listener.close() }
        try await wait("listening") { listener.port != nil }
        let sender = Link(to: .hostPort(host: "127.0.0.1", port: try #require(listener.port)))
        async let opened: Void = sender.open()
        var connections = listener.connections.makeAsyncIterator()
        let receiver = Link(try #require(await connections.next()))
        try await receiver.open()
        try await opened
        try await sender.send(String(repeating: "a", count: 2_000))
        await #expect(throws: LinkError.tooLarge) { try await receiver.receive(String.self, limit: 1_000) }
    }
}
