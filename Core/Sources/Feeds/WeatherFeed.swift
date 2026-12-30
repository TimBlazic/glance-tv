import Core
import Foundation

/// A town the person picked. The coordinates are rounded to about a kilometre.
public struct WeatherPlace: Codable, Equatable, Hashable, Sendable {
    public var name: String
    /// Tells towns with the same name apart.
    public var region: String
    public var latitude: Double
    public var longitude: Double

    public init(name: String, region: String, latitude: Double, longitude: Double) {
        self.name = name
        self.region = region
        self.latitude = (latitude * 100).rounded() / 100
        self.longitude = (longitude * 100).rounded() / 100
    }
}

/// Open-Meteo needs no key and no account.
public struct WeatherFeed: Sendable {
    private let fetch: Fetch

    public init(fetch: @escaping Fetch = HTTP.fetch) { self.fetch = fetch }

    public func places(_ name: String) async throws -> [WeatherPlace] {
        let answer = try await get("https://geocoding-api.open-meteo.com/v1/search", ["name": name, "count": "5", "language": "en"])
        return answer.results.list.compactMap { row in
            guard let name = row.name.string, let latitude = row.latitude.number, let longitude = row.longitude.number else { return nil }
            let region = [row.admin1.string, row.country.string].compactMap(\.self).filter { $0 != name }.joined(separator: ", ")
            return WeatherPlace(name: name, region: region, latitude: latitude, longitude: longitude)
        }
    }

    public func read(_ place: WeatherPlace, now: Date = .now) async throws -> Weather {
        let answer = try await get("https://api.open-meteo.com/v1/forecast", ["latitude": "\(place.latitude)", "longitude": "\(place.longitude)", "current": "temperature_2m"])
        guard let celsius = answer.current.temperature_2m.number else { throw FeedError.refused("Open-Meteo sent something unexpected") }
        return Weather(celsius: celsius, read: now)
    }

    private func get(_ address: String, _ values: [String: String]) async throws -> JSON {
        let url = URL(string: address)!.appending(queryItems: values.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) })
        let (data, response) = try await fetch(URLRequest(url: url))
        guard response.statusCode == 200, let answer = JSON(data: data) else { throw FeedError.refused("Open-Meteo did not answer") }
        return answer
    }
}
