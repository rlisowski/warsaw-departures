import Foundation

public struct Coordinate: Hashable, Sendable {
    static let metresPerDegree = 111_195.0

    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    private var longitudeScale: Double { cos(latitude * .pi / 180) }

    /// In metres. Treats the ground as flat, which is accurate enough within a city.
    public func distance(to other: Coordinate) -> Double {
        hypot(other.latitude - latitude, (other.longitude - longitude) * longitudeScale) * Self.metresPerDegree
    }

    /// Within about 65 m of the real position, so that the exact one never leaves the watch.
    var rounded: Coordinate {
        Coordinate(latitude: (latitude * 1000).rounded() / 1000, longitude: (longitude * 1000).rounded() / 1000)
    }

    func box(metres: Double) -> (min: Coordinate, max: Coordinate) {
        let vertical = metres / Self.metresPerDegree, horizontal = vertical / longitudeScale
        return (Coordinate(latitude: latitude - vertical, longitude: longitude - horizontal),
                Coordinate(latitude: latitude + vertical, longitude: longitude + horizontal))
    }
}

public struct NearbyStop: Hashable, Identifiable, Sendable {
    public let stop: StopSearchResult
    /// In metres, to the stop's nearest platform.
    public let distance: Double
    public var id: String { stop.id }
}

public enum DistanceText {
    /// "80 m" or "1.2 km".
    public static func make(_ metres: Double) -> String {
        let tens = max(10, Int((metres / 10).rounded()) * 10)
        return tens < 1000 ? "\(tens) m" : "\(tens / 1000).\(tens % 1000 / 100) km"
    }
}

extension [PlatformOption] {
    public func sortedByDistance(from origin: Coordinate) -> [PlatformOption] {
        sorted { origin.distance(to: $0.platform.coordinate) < origin.distance(to: $1.platform.coordinate) }
    }
}
