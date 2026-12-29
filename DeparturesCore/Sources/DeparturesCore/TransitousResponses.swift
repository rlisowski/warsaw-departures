import Foundation

public enum TransitousResponses {
    static let warsawPrefix = "pl-Warszawa_"

    public static func departures(from data: Data) throws -> [Departure] {
        let response = try decoder.decode(StopTimesResponse.self, from: data)
        var seen = Set<String>()
        return response.stopTimes.items
            .compactMap(departure)
            .filter { seen.insert($0.id).inserted }
    }

    public static func stops(from data: Data) throws -> [StopSearchResult] {
        // The service can return the same stop several times.
        var seen = Set<String>()
        return try decoder.decode(LossyArray<StopMatch>.self, from: data).items
            .filter { $0.id.hasPrefix(warsawPrefix) && $0.mayHaveBusOrTram && seen.insert($0.id).inserted }
            .map { match in
                StopSearchResult(
                    id: match.id, name: match.name,
                    town: match.areas?.first { $0.default == true }?.name,
                    latitude: match.lat, longitude: match.lon
                )
            }
    }

    public static func platforms(from data: Data, named name: String) throws -> [Platform] {
        try platforms(from: data)
            .filter { $0.stopName == name }
            .sorted { ($0.code, $0.id) < ($1.code, $1.id) }
    }

    /// Every bus and tram platform, in the order the service sent them.
    static func platforms(from data: Data) throws -> [Platform] {
        try decoder.decode(LossyArray<MapStop>.self, from: data).items
            .compactMap { stop -> Platform? in
                let modes = Set((stop.modes ?? []).compactMap(TransitMode.init(apiValue:)))
                guard stop.stopId.hasPrefix(warsawPrefix), !modes.isEmpty else { return nil }
                return Platform(
                    id: stop.stopId, code: stop.stopCode ?? "", stopName: stop.name, modes: modes,
                    coordinate: Coordinate(latitude: stop.lat, longitude: stop.lon))
            }
    }

    private static func departure(from item: StopTime) -> Departure? {
        guard
            let mode = TransitMode(apiValue: item.mode),
            let expected = item.place.departure,
            item.place.pickupType != "NOT_ALLOWED",
            let line = [item.displayName, item.routeShortName].compactMap(\.self).first(where: { !$0.isEmpty })
        else { return nil }
        let scheduled = item.place.scheduledDeparture ?? expected
        let isCancelled = item.cancelled == true || item.tripCancelled == true || item.place.cancelled == true
        return Departure(
            id: "\(item.tripId)|\(item.place.stopId)|\(scheduled.ISO8601Format())",
            line: line,
            headsign: item.headsign ?? item.tripTo?.name ?? "",
            mode: mode,
            scheduled: scheduled,
            expected: expected,
            isLive: item.realTime == true,
            isCancelled: isCancelled,
            platformID: item.place.stopId,
            platformCode: item.place.stopCode ?? "",
            stopName: item.place.name
        )
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

private extension TransitMode {
    init?(apiValue: String) {
        switch apiValue {
        case "BUS": self = .bus
        case "TRAM": self = .tram
        default: return nil
        }
    }
}

/// Decodes the items it can and skips malformed ones, so one bad item doesn't hide the rest.
/// Fails if none can be read, because that means the format has changed.
private struct LossyArray<Element: Decodable>: Decodable {
    let items: [Element]

    private struct Attempt: Decodable {
        let value: Element?
        init(from decoder: any Decoder) throws { value = try? Element(from: decoder) }
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let attempts = try container.decode([Attempt].self)
        items = attempts.compactMap(\.value)
        if items.isEmpty && !attempts.isEmpty {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "No readable items")
        }
    }
}

private struct StopTimesResponse: Decodable {
    let stopTimes: LossyArray<StopTime>
}

private struct StopTime: Decodable {
    struct Place: Decodable {
        let name: String
        let stopId: String
        let stopCode: String?
        let departure: Date?
        let scheduledDeparture: Date?
        let pickupType: String?
        let cancelled: Bool?
    }

    struct Terminus: Decodable {
        let name: String
    }

    let place: Place
    let mode: String
    let tripId: String
    let headsign: String?
    let tripTo: Terminus?
    let displayName: String?
    let routeShortName: String?
    let realTime: Bool?
    let cancelled: Bool?
    let tripCancelled: Bool?
}

private struct StopMatch: Decodable {
    struct Area: Decodable {
        let name: String
        let `default`: Bool?
    }

    let id: String
    let name: String
    let lat: Double
    let lon: Double
    let areas: [Area]?
    let modes: [String]?

    /// False only when the service says that nothing but other transport, such as the metro, stops here.
    var mayHaveBusOrTram: Bool {
        guard let modes, !modes.isEmpty else { return true }
        return modes.contains { TransitMode(apiValue: $0) != nil }
    }
}

private struct MapStop: Decodable {
    let stopId: String
    let stopCode: String?
    let name: String
    let lat: Double
    let lon: Double
    let modes: [String]?
}
