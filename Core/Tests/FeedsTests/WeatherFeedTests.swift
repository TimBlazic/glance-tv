import Core
import Foundation
import Testing
@testable import Feeds

@Suite struct WeatherFeedTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func findsPlacesAndRoundsWhereTheyAre() async throws {
        let server = FakeServer(["/v1/search": { _ in
            (200, ["results": [["name": "Vienna", "admin1": "Vienna", "country": "Austria", "latitude": 48.20849, "longitude": 16.37208], ["name": "Vienna", "admin1": "Georgia", "country": "United States", "latitude": 32.09156, "longitude": -83.79545]]])
        }])
        let places = try await WeatherFeed(fetch: server.fetch).places("São Paulo & co")
        #expect(places.map(\.region) == ["Austria", "Georgia, United States"])
        #expect(places[0].latitude == 48.21 && places[1].longitude == -83.8)
        #expect(URLComponents(url: server.requests[0].url!, resolvingAgainstBaseURL: false)?.value("name") == "São Paulo & co")
        #expect(try await WeatherFeed(fetch: FakeServer(["/v1/search": { _ in (200, ["generationtime_ms": 1]) }]).fetch).places("Xyzzy").isEmpty)
    }

    @Test func readsTheTemperature() async throws {
        let place = WeatherPlace(name: "Vienna", region: "Austria", latitude: 48.2, longitude: 16.4)
        let feed = WeatherFeed(fetch: FakeServer(["/v1/forecast": { $0.value("latitude") == "48.2" ? (200, ["current": ["temperature_2m": -0.4]]) : (400, [:]) }]).fetch)
        #expect(try await feed.read(place, now: now) == Weather(celsius: -0.4, read: now))
        await #expect(throws: FeedError.self) { try await WeatherFeed(fetch: FakeServer([:]).fetch).read(place, now: now) }
    }

    @Test func showsWholeDegreesWhileTheyAreFresh() {
        let weather = Weather(celsius: -0.4, read: now)
        #expect(weather.text(now: now, isFahrenheit: false) == "0°" && weather.text(now: now, isFahrenheit: true) == "31°")
        #expect(weather.text(now: now + 7_200, isFahrenheit: false) == nil)
    }
}
