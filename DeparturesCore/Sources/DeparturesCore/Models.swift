import Foundation

public enum TransitMode: String, Codable, Sendable {
    case bus, tram
}

public struct StopSearchResult: Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let town: String?
    public let latitude: Double
    public let longitude: Double

    public init(id: String, name: String, town: String?, latitude: Double, longitude: Double) {
        self.id = id
        self.name = name
        self.town = town
        self.latitude = latitude
        self.longitude = longitude
    }
}

/// One numbered pole of a stop, which serves one direction of travel.
public struct Platform: Hashable, Identifiable, Sendable {
    public let id: String
    public let code: String
    public let stopName: String
    public let modes: Set<TransitMode>
    public let coordinate: Coordinate

    public init(id: String, code: String, stopName: String, modes: Set<TransitMode>, coordinate: Coordinate) {
        self.id = id
        self.code = code
        self.stopName = stopName
        self.modes = modes
        self.coordinate = coordinate
    }
}

public struct PlatformOption: Hashable, Identifiable, Sendable {
    public let platform: Platform
    public let directions: [String]
    public var id: String { platform.id }

    public init(platform: Platform, directions: [String]) {
        self.platform = platform
        self.directions = directions
    }
}

public struct StopSelection: Codable, Hashable, Sendable {
    public enum Scope: String, Codable, Sendable {
        case platform, all
    }

    /// Always the ID of a bus or tram platform, also when `scope` is `.all`.
    public let stopID: String
    public let stopName: String
    public let platformCode: String?
    public let scope: Scope

    public init(stopID: String, stopName: String, platformCode: String?, scope: Scope) {
        self.stopID = stopID
        self.stopName = stopName
        self.platformCode = platformCode
        self.scope = scope
    }

    public var title: String {
        [stopName, platformCode].compactMap(\.self).joined(separator: " ")
    }
}

public struct Departure: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let line: String
    public let headsign: String
    public let mode: TransitMode
    public let scheduled: Date
    public let expected: Date
    public let isLive: Bool
    public let isCancelled: Bool
    public let platformID: String
    public let platformCode: String
    public let stopName: String

    public init(
        id: String, line: String, headsign: String, mode: TransitMode, scheduled: Date, expected: Date,
        isLive: Bool, isCancelled: Bool, platformID: String, platformCode: String, stopName: String
    ) {
        self.id = id
        self.line = line
        self.headsign = headsign
        self.mode = mode
        self.scheduled = scheduled
        self.expected = expected
        self.isLive = isLive
        self.isCancelled = isCancelled
        self.platformID = platformID
        self.platformCode = platformCode
        self.stopName = stopName
    }

    /// The time to show and sort by. A cancelled trip has no meaningful expected time.
    public var effectiveTime: Date { isCancelled ? scheduled : expected }
}

public struct DepartureSnapshot: Codable, Equatable, Sendable {
    public let selection: StopSelection
    public let departures: [Departure]
    public let fetchedAt: Date

    public init(selection: StopSelection, departures: [Departure], fetchedAt: Date) {
        self.selection = selection
        self.departures = departures
        self.fetchedAt = fetchedAt
    }
}
