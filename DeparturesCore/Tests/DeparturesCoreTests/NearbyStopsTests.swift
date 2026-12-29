import Foundation
import Testing
@testable import DeparturesCore

@Suite struct NearbyStopsTests {
    let here = Coordinate(latitude: 52.22512, longitude: 20.99047)

    /// A stop's pole this many metres north of `here`.
    func pole(_ name: String, _ code: String, north metres: Double, modes: String = #""BUS""#, prefix: String = "pl-Warszawa_") -> String {
        let latitude = here.latitude + metres / 111_195
        return #"{"name":"\#(name)","stopId":"\#(prefix)\#(name)\#(code)","stopCode":"\#(code)","lat":\#(latitude),"lon":\#(here.longitude),"modes":[\#(modes)]}"#
    }

    func transport(_ replies: [[String]]) -> StubTransport {
        let count = Counter()
        return StubTransport { _ in (200, Data("[\(replies[count.next()].joined(separator: ","))]".utf8)) }
    }

    func nearby(_ transport: StubTransport) async throws -> [NearbyStop] {
        try await TransitousClient(transport: transport, appVersion: "1.0").nearbyStops(around: here)
    }

    @Test func distanceIsInMetres() {
        let north = Coordinate(latitude: here.latitude + 0.001, longitude: here.longitude)
        let east = Coordinate(latitude: here.latitude, longitude: here.longitude + 0.001)
        #expect(abs(here.distance(to: north) - 111.2) < 1)
        #expect(abs(here.distance(to: east) - 68.1) < 1)
        #expect(here.distance(to: here) == 0)
    }

    @Test(arguments: [(0.0, "10 m"), (84, "80 m"), (347, "350 m"), (994, "990 m"), (996, "1.0 km"), (1240, "1.2 km")])
    func distanceText(metres: Double, expected: String) {
        #expect(DistanceText.make(metres) == expected)
    }

    @Test func groupsPolesByStopNearestFirst() async throws {
        let stops = try await nearby(transport([[
            pole("Far", "01", north: 400), pole("Near", "02", north: 200), pole("Near", "01", north: 80),
        ]]))
        #expect(stops.map(\.stop.name) == ["Near", "Far"])
        #expect(stops.first?.stop.id == "pl-Warszawa_Near01")
        #expect(abs((stops.first?.distance ?? 0) - 80) < 1)
    }

    @Test func leavesOutMetroOtherNetworksAndDistantStops() async throws {
        let stops = try await nearby(transport([[
            pole("Metro", "M", north: 50, modes: #""SUBWAY""#), pole("Coach", "01", north: 60, prefix: "eu-flixbus_"),
            pole("Outside", "01", north: 560), pole("Tram", "01", north: 300, modes: #""TRAM""#),
        ]]))
        #expect(stops.map(\.stop.name) == ["Tram"])
    }

    @Test func showsAtMostTen() async throws {
        let stops = try await nearby(transport([(1...14).map { pole("S\($0)", "01", north: Double($0) * 30) }]))
        #expect(stops.map(\.stop.name) == (1...10).map { "S\($0)" })
    }

    @Test func looksFurtherOnlyWhenNothingIsClose() async throws {
        let close = transport([[pole("Close", "01", north: 100)]])
        _ = try await nearby(close)
        #expect(close.requests.count == 1)

        let far = transport([[], [pole("Village", "01", north: 1200), pole("Outside", "01", north: 1550)]])
        #expect(try await nearby(far).map(\.stop.name) == ["Village"])
        #expect(far.requests.count == 2)

        #expect(try await nearby(transport([[], []])).isEmpty)
    }

    @Test func sendsOnlyARoundedArea() async throws {
        let stub = transport([[pole("Close", "01", north: 100)]])
        _ = try await nearby(stub)
        let url = try #require(stub.requests.first?.url)
        #expect(url.path() == "/api/v1/map/stops")
        // Centred on 52.225, 20.990 and not on the exact position.
        #expect(url.query()?.removingPercentEncoding == "max=52.2304,20.9988&min=52.2196,20.9812")
    }

    @Test func realResponseFindsTheStop() async throws {
        let data = try fixture("platforms")
        let stops = try await nearby(StubTransport { _ in (200, data) })
        #expect(stops.first?.stop.name == "Pl. Zawiszy")
        #expect(stops.filter { $0.stop.name == "Pl. Zawiszy" }.count == 1)
    }

    @Test func platformsSortByDistance() throws {
        let options = try TransitousResponses.platforms(from: fixture("platforms"), named: "Pl. Zawiszy")
            .map { PlatformOption(platform: $0, directions: []) }
        let sorted = options.sortedByDistance(from: here)
        #expect(sorted.first?.platform.code == "05")
        #expect(sorted.count == options.count)
        let distances = sorted.map { here.distance(to: $0.platform.coordinate) }
        #expect(distances == distances.sorted())
    }
}
