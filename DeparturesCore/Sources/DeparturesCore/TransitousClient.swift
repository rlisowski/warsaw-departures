import Foundation

public protocol TransitService: Sendable {
    func searchStops(_ query: String) async throws -> [StopSearchResult]
    /// At most ten stops, nearest first.
    func nearbyStops(around coordinate: Coordinate) async throws -> [NearbyStop]
    func platformOptions(for stop: StopSearchResult) async throws -> [PlatformOption]
    /// Sorted by `effectiveTime`.
    func departures(for selection: StopSelection) async throws -> [Departure]
}

public enum TransitError: Error, Equatable {
    case stopNotFound
    case badStatus(Int)
    case unreadableResponse
    case unreachable
}

public protocol HTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionTransport: HTTPTransport {
    static var configuration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        // The request's own timeout starts again whenever data arrives. This one covers the whole transfer.
        configuration.timeoutIntervalForResource = 10
        return configuration
    }

    private let session = URLSession(configuration: Self.configuration)

    public init() {}

    public func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw TransitError.unreadableResponse }
        return (data, http)
    }
}

public struct TransitousClient: TransitService {
    private static let base = URL(string: "https://api.transitous.org/api")!
    private static let contact = "https://github.com/rlisowski/warsaw-departures"

    private let transport: any HTTPTransport
    private let userAgent: String

    public init(transport: any HTTPTransport, appVersion: String) {
        self.transport = transport
        userAgent = "WarsawDepartures/\(appVersion) (+\(Self.contact))"
    }

    public func searchStops(_ query: String) async throws -> [StopSearchResult] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2 else { return [] }
        return try await get(
            "v1/geocode", ["text": text, "type": "STOP", "place": "52.23,21.01", "placeBias": "5"],
            decode: TransitousResponses.stops
        )
    }

    public func nearbyStops(around coordinate: Coordinate) async throws -> [NearbyStop] {
        for radius in [500.0, 1500] {
            // The extra 100 m makes up for searching around a rounded position.
            let box = coordinate.rounded.box(metres: radius + 100)
            let platforms = try await get("v1/map/stops", [
                "min": Self.coordinate(box.min.latitude, box.min.longitude),
                "max": Self.coordinate(box.max.latitude, box.max.longitude),
            ], decode: TransitousResponses.platforms(from:))

            var names = Set<String>()
            let stops = platforms
                .map { (platform: $0, distance: coordinate.distance(to: $0.coordinate)) }
                .filter { $0.distance <= radius }
                .sorted { $0.distance < $1.distance }
                .filter { names.insert($0.platform.stopName).inserted }
                .prefix(10)
                .map { nearest in
                    NearbyStop(stop: StopSearchResult(
                        id: nearest.platform.id, name: nearest.platform.stopName, town: nil,
                        latitude: nearest.platform.coordinate.latitude, longitude: nearest.platform.coordinate.longitude
                    ), distance: nearest.distance)
                }
            if !stops.isEmpty { return stops }
        }
        return []
    }

    public func platformOptions(for stop: StopSearchResult) async throws -> [PlatformOption] {
        // About 500 m in each direction.
        let platforms = try await get("v1/map/stops", [
            "min": Self.coordinate(stop.latitude - 0.0045, stop.longitude - 0.0073),
            "max": Self.coordinate(stop.latitude + 0.0045, stop.longitude + 0.0073),
        ], decode: { try TransitousResponses.platforms(from: $0, named: stop.name) })
        guard let first = platforms.first else { return [] }

        let everything = StopSelection(stopID: first.id, stopName: stop.name, platformCode: nil, scope: .all)
        var upcoming: [Departure] = []
        do {
            upcoming = try await departures(for: everything)
        } catch is TransitError {
            // Directions are only a hint. The platforms can still be chosen without them.
        }
        return platforms.map { platform in
            var directions: [String] = []
            for departure in upcoming where departure.platformID == platform.id && directions.count < 3 {
                let direction = "\(departure.line) → \(departure.headsign)"
                if !directions.contains(direction) { directions.append(direction) }
            }
            return PlatformOption(platform: platform, directions: directions)
        }
    }

    public func departures(for selection: StopSelection) async throws -> [Departure] {
        var query = ["stopId": selection.stopID, "withAlerts": "false"]
        switch selection.scope {
        case .platform:
            query["n"] = "60"
            query["exactRadius"] = "true"
            query["radius"] = "1"
        case .all:
            query["n"] = "150"
        }
        return try await get("v5/stoptimes", query, decode: TransitousResponses.departures)
            .filter { selection.scope == .platform || $0.stopName == selection.stopName }
            .sorted { $0.effectiveTime < $1.effectiveTime }
    }

    private func get<Value>(
        _ path: String, _ query: [String: String], decode: (Data) throws -> Value
    ) async throws -> Value {
        let url = Self.base.appending(path: path)
            .appending(queryItems: query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) })
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport.data(for: request)
        } catch let error as URLError {
            throw error.code == .cancelled ? CancellationError() : TransitError.unreachable
        }
        guard response.statusCode == 200 else {
            // Other 404s mean the service changed, which choosing another stop wouldn't fix.
            let isMissingStop = response.statusCode == 404
                && String(decoding: data, as: UTF8.self).contains("stop_found=false")
            throw isMissingStop ? TransitError.stopNotFound : TransitError.badStatus(response.statusCode)
        }
        do {
            return try decode(data)
        } catch {
            throw TransitError.unreadableResponse
        }
    }

    private static func coordinate(_ latitude: Double, _ longitude: Double) -> String {
        String(format: "%.4f,%.4f", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude)
    }
}
