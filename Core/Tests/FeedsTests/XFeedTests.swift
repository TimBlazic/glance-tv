import Core
import EventKit
import Foundation
import ImageIO
import Testing
@testable import Feeds

@Suite final class XFeedTests {
    private let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString)/x.json")
    private let account = XAccount(name: "@ana", token: " made-up ")!
    private let noon = Date(timeIntervalSince1970: 1_800_014_400)

    deinit { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }

    private func server(followers: Int = 100, post: String = "1", views: Int = 10, status: Int = 200) -> FakeServer {
        FakeServer([
            "/2/users/by/username/ana": { _ in (status, ["data": ["id": "42", "name": "Ana", "username": "ana", "public_metrics": ["followers_count": followers]]]) },
            "/2/users/42/tweets": { _ in (200, ["data": [["id": post, "text": "Hello", "created_at": "2027-01-14T10:00:00.000Z", "public_metrics": ["impression_count": views, "like_count": 2, "retweet_count": 1, "reply_count": 3]]]]) },
        ])
    }

    private func feed(_ server: FakeServer) -> XFeed { XFeed(account: account, file: file, fetch: server.fetch) }

    @Test func sendsTheTokenAndAsksForFewPosts() async {
        let server = server()
        _ = await feed(server).read(now: noon)
        #expect(server.requests.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer made-up" })
        #expect(server.requests.last?.url?.query()?.contains("max_results=5") == true)
    }

    @Test func namesAreCheckedBeforeTheyReachTheAddress() {
        #expect(XAccount(name: " @Ana_1 ", token: "t")?.name == "Ana_1")
        for name in ["", "@", "a/b", "a b", "../me", "ana?x=1"] { #expect(XAccount(name: name, token: "t") == nil, "\(name)") }
    }

    @Test func asksOncePerDayEvenAfterARestart() async {
        let server = server()
        let first = await feed(server).read(now: noon)
        #expect(first.value?.followers == 100 && first.value?.handle == "ana")
        #expect(first.value?.posts.first?.views == 10)
        #expect(server.requests.count == 2)
        #expect(await feed(server).read(now: noon + 3_600) == first)
        #expect(server.requests.count == 2)
        _ = await feed(server).read(now: noon + 86_400)
        #expect(server.requests.count == 4)
    }

    @Test func keepsDaysAndPostsAndRefreshesTheirNumbers() async {
        _ = await feed(server(followers: 100, post: "1", views: 10)).read(now: noon)
        _ = await feed(server(followers: 103, post: "1", views: 50)).read(now: noon + 86_400)
        let stats = await feed(server(followers: 109, post: "2", views: 5)).read(now: noon + 2 * 86_400).value
        #expect(stats?.days.map(\.followers) == [100, 103, 109])
        #expect(stats?.changes.map(\.new) == [3, 6])
        #expect(stats?.bestPosts(since: .distantPast).map(\.id) == ["1", "2"])
        #expect(stats?.posts.first { $0.id == "1" }?.views == 50)
        #expect(stats?.posts.first { $0.id == "1" }?.read == noon + 86_400)
    }

    @Test func aRefusalIsNotRepeatedTheSameDay() async {
        let refused = server(status: 401)
        #expect(await feed(refused).read(now: noon).problem == "X does not accept this Bearer Token")
        _ = await feed(refused).read(now: noon + 60)
        #expect(refused.requests.count == 1)
    }

    @Test func connectingChecksOnceAndKeepsNothingWhenRefused() async throws {
        for (status, problem) in [(401, "X does not accept this Bearer Token"), (402, "Your X account has no credits left"), (404, "X does not know @ana")] {
            let refused = feed(server(status: status))
            await #expect(throws: FeedError.refused(problem)) { try await refused.connect(now: noon) }
        }
        #expect(!FileManager.default.fileExists(atPath: file.path))
        let server = server()
        #expect(try await feed(server).connect(now: noon).value?.followers == 100)
        _ = await feed(server).read(now: noon + 3_600)
        #expect(server.requests.count == 2)
    }

    @Test func boughtCreditsWorkTheSameDay() async {
        #expect(await feed(server(status: 402)).read(now: noon).problem == "Your X account has no credits left")
        #expect(await feed(server()).read(now: noon + 1_800).value?.followers == 100)
    }

    @Test func aSecondTryAsksOnlyForThePosts() async {
        let broken = FakeServer(["/2/users/by/username/ana": { _ in (200, ["data": ["id": "42", "name": "Ana", "username": "ana", "public_metrics": ["followers_count": 100]]]) }, "/2/users/42/tweets": { _ in (402, [String: Any]()) }])
        #expect(await feed(broken).read(now: noon).value?.followers == 100)
        let server = server()
        #expect(await feed(server).read(now: noon + 1_800).value?.posts.count == 1)
        #expect(server.requests.count == 1)
    }

    @Test func refreshAsksAgainButNotWithinAMinute() async {
        _ = await feed(server(followers: 100)).read(now: noon)
        let server = server(followers: 107), feed = feed(server)
        #expect(await feed.refresh(now: noon + 3_600).value?.followers == 107)
        #expect(server.requests.count == 2)
        _ = await feed.refresh(now: noon + 3_630)
        #expect(server.requests.count == 2)
        _ = await feed.refresh(now: noon + 3_661)
        _ = await feed.read(now: noon + 3_700)
        #expect(server.requests.count == 4)
    }

    @Test func manyPressesAtOnceAskOnce() async {
        let server = server(), feed = feed(server)
        await withTaskGroup { group in for _ in 0..<5 { group.addTask { [noon] in _ = await feed.refresh(now: noon) } } }
        #expect(server.requests.count == 2)
    }

    @Test func aFailedRefreshKeepsTheNumbers() async {
        _ = await feed(server(followers: 100)).read(now: noon)
        let offline = XFeed(account: account, file: file) { _ in throw FeedError.offline }
        let source = await offline.refresh(now: noon + 3_600)
        #expect(source.problem == "No internet connection" && source.value?.followers == 100 && source.updated == noon)
    }

    @Test func anotherAccountStartsOver() async {
        _ = await feed(server()).read(now: noon)
        let other = XFeed(account: XAccount(name: "ben", token: "t")!, file: file) { _ in throw FeedError.offline }
        #expect(await other.read(now: noon).value == nil)
    }

    @Test func offlineTriesAgainAndKeepsTheLastNumbers() async {
        _ = await feed(server()).read(now: noon)
        let offline = XFeed(account: account, file: file) { _ in throw FeedError.offline }
        let source = await offline.read(now: noon + 86_400)
        #expect(source.problem == "No internet connection" && source.value?.followers == 100 && source.updated == noon)
        #expect(await feed(server(followers: 101)).read(now: noon + 86_500).value?.followers == 101)
    }
}

@Suite struct SmallFeedTests {
    @Test func calendarsKnowWhereTheyComeFrom() {
        #expect(CalendarFeed.origin(type: .calDAV, account: "Google") == .google)
        #expect(CalendarFeed.origin(type: .calDAV, account: "someone@gmail.com") == .google)
        #expect(CalendarFeed.origin(type: .calDAV, account: "iCloud") == .apple)
        #expect(CalendarFeed.origin(type: .local, account: "On My Mac") == .apple)
        #expect(CalendarFeed.origin(type: .exchange, account: "Work") == .other)
    }

    @Test func notesKeepTheirFirstLinesWithoutLinks() {
        #expect(CalendarFeed.lines("<b>Bring</b> the plan &amp; a pen<br>https://meet.example.com/abc<p>Second</p>\n\n───────\nThird\nFourth", limit: 3) == "Bring the plan & a pen\nSecond\nThird")
        #expect(CalendarFeed.lines("Join: https://example.com", limit: 2) == nil)
        #expect(CalendarFeed.lines(nil, limit: 2) == nil)
    }

    @Test func picturesAreMadeSmallerWithoutTheirPlace() throws {
        let context = try #require(CGContext(data: nil, width: 400, height: 200, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let data = NSMutableData()
        let target = try #require(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(target, try #require(context.makeImage()), [kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 10.0, kCGImagePropertyGPSLatitudeRef: "N"]] as CFDictionary)
        #expect(CGImageDestinationFinalize(target))
        func properties(_ data: Data) throws -> [CFString: Any] {
            let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
            return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        }
        #expect(try properties(data as Data)[kCGImagePropertyGPSDictionary] != nil)
        let small = try properties(try #require(PictureFile.prepare(data as Data, side: 100)))
        #expect(small[kCGImagePropertyPixelWidth] as? Int == 100 && small[kCGImagePropertyGPSDictionary] == nil)
        #expect(PictureFile.prepare(Data("not a picture".utf8)) == nil)
    }

    @Test func linksGetTheirTitle() async {
        let server = FakeServer([
            "/oembed": { _ in (200, ["title": "A film", "author_name": "Somebody"]) },
            "/lookup": { $0.value("country") == "si" ? (200, ["results": [["trackName": "A song", "artistName": "A band"]]]) : (404, [String: Any]()) },
        ])
        let video = await LinkDetails.find("https://youtu.be/abc", .video("abc"), fetch: server.fetch)
        #expect(video.title == "A film" && video.detail == "Somebody" && video.picture == nil)
        let song = await LinkDetails.find("https://music.apple.com/si/album/x/1?i=2", .song("2"), fetch: server.fetch)
        #expect(song.title == "A song" && song.detail == "A band")
        let unknown = await LinkDetails.find("https://youtu.be/abc", .video("abc")) { _ in throw FeedError.offline }
        #expect(unknown.title == "YouTube video")
    }
}
