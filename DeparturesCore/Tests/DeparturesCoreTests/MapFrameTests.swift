import Testing
@testable import DeparturesCore

@Suite struct MapFrameTests {
    let south = Coordinate(latitude: 52.22, longitude: 20.99)
    var north: Coordinate { Coordinate(latitude: 52.22 + 1000 / 111_195, longitude: 20.99) }

    @Test func emptyIsNil() {
        #expect(MapFrame.fitting([], minimumMetres: 200) == nil)
    }

    @Test func onePointUsesTheMinimum() throws {
        let frame = try #require(MapFrame.fitting([south], minimumMetres: 200))
        #expect(frame.center == south)
        #expect(frame.latitudeMetres == 200)
        #expect(frame.longitudeMetres == 200)
    }

    @Test func addsMargin() throws {
        let frame = try #require(MapFrame.fitting([south, north], minimumMetres: 200))
        #expect(abs(frame.latitudeMetres - 1200) < 5)
        #expect(frame.longitudeMetres == 200)
    }

    @Test func centresBetweenPoints() throws {
        let east = Coordinate(latitude: north.latitude, longitude: 21)
        let frame = try #require(MapFrame.fitting([south, east], minimumMetres: 200))
        let midpoint = Coordinate(latitude: (south.latitude + east.latitude) / 2, longitude: 20.995)
        #expect(frame.center.distance(to: midpoint) < 1)
    }

    @Test func realStopFits() throws {
        let platforms = try TransitousResponses.platforms(from: fixture("platforms"), named: "Pl. Zawiszy")
        #expect(platforms.count > 1)
        let frame = try #require(MapFrame.fitting(platforms.map(\.coordinate), minimumMetres: 200))
        for coordinate in platforms.map(\.coordinate) {
            let north = Coordinate(latitude: coordinate.latitude, longitude: frame.center.longitude)
            let east = Coordinate(latitude: frame.center.latitude, longitude: coordinate.longitude)
            #expect(frame.center.distance(to: north) <= frame.latitudeMetres / 2)
            #expect(frame.center.distance(to: east) <= frame.longitudeMetres / 2)
        }
    }
}
