/// The area of a map to show.
public struct MapFrame: Equatable, Sendable {
    public let center: Coordinate
    public let latitudeMetres, longitudeMetres: Double

    /// Contains every coordinate with a 20% margin, and is at least `minimumMetres` in each direction. Nil if empty.
    public static func fitting(_ coordinates: [Coordinate], minimumMetres: Double) -> MapFrame? {
        let latitudes = coordinates.map(\.latitude), longitudes = coordinates.map(\.longitude)
        guard let south = latitudes.min(), let north = latitudes.max(),
              let west = longitudes.min(), let east = longitudes.max() else { return nil }

        let center = Coordinate(latitude: (south + north) / 2, longitude: (west + east) / 2)
        let height = Coordinate(latitude: south, longitude: center.longitude)
            .distance(to: Coordinate(latitude: north, longitude: center.longitude))
        let width = Coordinate(latitude: center.latitude, longitude: west)
            .distance(to: Coordinate(latitude: center.latitude, longitude: east))
        return MapFrame(
            center: center,
            latitudeMetres: max(height * 1.2, minimumMetres),
            longitudeMetres: max(width * 1.2, minimumMetres))
    }
}
