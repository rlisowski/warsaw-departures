import Foundation
import Synchronization
import Testing
@testable import DeparturesCore

/// Answers requests by path and records them.
final class StubTransport: HTTPTransport {
    typealias Reply = @Sendable (URLRequest) throws -> (Int, Data)
    private let reply: Reply
    private let recorded = Mutex<[URLRequest]>([])
    var requests: [URLRequest] { recorded.withLock { $0 } }

    init(_ reply: @escaping Reply) { self.reply = reply }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        recorded.withLock { $0.append(request) }
        let (status, data) = try reply(request)
        let url = try #require(request.url)
        return (data, try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)))
    }
}

@Suite struct TransitousClientTests {
    let one = StopSelection(stopID: "pl-Warszawa_400103", stopName: "Pl. Zawiszy", platformCode: "03", scope: .platform)
    let all = StopSelection(stopID: "pl-Warszawa_400103", stopName: "Pl. Zawiszy", platformCode: nil, scope: .all)

    func client(_ transport: StubTransport) -> TransitousClient {
        TransitousClient(transport: transport, appVersion: "1.0")
    }

    func query(_ request: URLRequest?) throws -> [String: String] {
        let url = try #require(request?.url)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }

    func expectError(_ expected: TransitError, _ reply: @escaping StubTransport.Reply) async {
        await #expect(throws: expected) { try await client(StubTransport(reply)).departures(for: one) }
    }

    @Test func platformRequest() async throws {
        let data = try fixture("stoptimes")
        let transport = StubTransport { _ in (200, data) }
        let departures = try await client(transport).departures(for: one)
        #expect(departures.count == 60)
        #expect(departures.map(\.effectiveTime) == departures.map(\.effectiveTime).sorted())
        #expect(transport.requests.first?.url?.host() == "api.transitous.org")
        #expect(transport.requests.first?.url?.path() == "/api/v5/stoptimes")
        #expect(try query(transport.requests.first) == [
            "stopId": "pl-Warszawa_400103", "exactRadius": "true", "radius": "1", "n": "60", "withAlerts": "false",
        ])
    }

    @Test func allPlatformsRequest() async throws {
        let data = try Data(String(decoding: fixture("stoptimes-edge"), as: UTF8.self)
            .replacing("\"name\":\"Pl. Zawiszy\"", with: "\"name\":\"Elsewhere\"", maxReplacements: 1).utf8)
        let transport = StubTransport { _ in (200, data) }
        let departures = try await client(transport).departures(for: all)
        #expect(departures.count == 2)
        #expect(departures.allSatisfy { $0.stopName == "Pl. Zawiszy" })
        #expect(try query(transport.requests.first) == ["stopId": "pl-Warszawa_400103", "n": "150", "withAlerts": "false"])
    }

    @Test func identifiesItself() async throws {
        let data = try fixture("stoptimes")
        let transport = StubTransport { _ in (200, data) }
        _ = try await client(transport).departures(for: one)
        let request = try #require(transport.requests.first)
        #expect(request.value(forHTTPHeaderField: "User-Agent")
            == "WarsawDepartures/1.0 (+https://github.com/rlisowski/warsaw-departures)")
        #expect(request.timeoutInterval == 10)
    }

    @Test func slowTransfersAreLimitedInTotal() {
        #expect(URLSessionTransport.configuration.timeoutIntervalForResource == 10)
    }

    @Test func searchIsBiasedToWarsaw() async throws {
        let data = try fixture("stops")
        let transport = StubTransport { _ in (200, data) }
        let stops = try await client(transport).searchStops(" Zawiszy ")
        #expect(stops.first?.name == "Pl. Zawiszy")
        #expect(transport.requests.first?.url?.path() == "/api/v1/geocode")
        #expect(try query(transport.requests.first)
            == ["text": "Zawiszy", "type": "STOP", "place": "52.23,21.01", "placeBias": "5"])
    }

    @Test func shortQuerySkipsNetwork() async throws {
        let transport = StubTransport { _ in (500, Data()) }
        #expect(try await client(transport).searchStops(" z ").isEmpty)
        #expect(transport.requests.isEmpty)
    }

    @Test func unknownStop() async {
        await expectError(.stopNotFound) { _ in
            (404, Data(#"{"error":"no radius: stop_found=false, center_parsed=false"}"#.utf8))
        }
    }

    @Test func retiredEndpoint() async {
        await expectError(.badStatus(404)) { _ in (404, Data("Not Found".utf8)) }
    }

    @Test func serverError() async {
        await expectError(.badStatus(503)) { _ in (503, Data()) }
    }

    @Test(arguments: [URLError.Code.notConnectedToInternet, .timedOut])
    func offline(code: URLError.Code) async {
        await expectError(.unreachable) { _ in throw URLError(code) }
    }

    @Test func htmlBody() async {
        await expectError(.unreadableResponse) { _ in (200, Data("<html>".utf8)) }
    }

    @Test func cancellation() async {
        let transport = StubTransport { _ in throw URLError(.cancelled) }
        await #expect(throws: CancellationError.self) { try await client(transport).departures(for: one) }
    }

    @Test func metroResultOffersSurfacePlatforms() async throws {
        let platforms = try fixture("platforms"), times = try fixture("stoptimes")
        let transport = StubTransport { ($0.url?.path() ?? "").hasSuffix("map/stops") ? (200, platforms) : (200, times) }
        let metro = StopSearchResult(
            id: "pl-Warszawa_7013M", name: "Pl. Zawiszy", town: "Warszawa", latitude: 52.2252, longitude: 20.9905)
        let options = try await client(transport).platformOptions(for: metro)
        #expect(options.count == 10)
        #expect(try query(transport.requests.first) == ["min": "52.2207,20.9832", "max": "52.2297,20.9978"])
        #expect(try query(transport.requests.last)["stopId"] == "pl-Warszawa_400102")
    }

    @Test func directionsAreSummarised() async throws {
        let platforms = try fixture("platforms"), times = try fixture("stoptimes")
        let transport = StubTransport { ($0.url?.path() ?? "").hasSuffix("map/stops") ? (200, platforms) : (200, times) }
        let stop = StopSearchResult(
            id: "pl-Warszawa_400105", name: "Pl. Zawiszy", town: "Warszawa", latitude: 52.2252, longitude: 20.9905)
        let options = try await client(transport).platformOptions(for: stop)
        let third = try #require(options.first { $0.platform.code == "03" })
        #expect(third.directions.count == 3)
        #expect(Set(third.directions).count == 3)
        #expect(third.directions.first == "175 → Pl. Piłsudskiego")
        #expect(options.first { $0.platform.code == "04" }?.directions == [])
    }

    @Test func platformsSurviveMissingDepartures() async throws {
        let platforms = try fixture("platforms")
        let transport = StubTransport { ($0.url?.path() ?? "").hasSuffix("map/stops") ? (200, platforms) : (503, Data()) }
        let stop = StopSearchResult(
            id: "pl-Warszawa_400105", name: "Pl. Zawiszy", town: "Warszawa", latitude: 52.2252, longitude: 20.9905)
        let options = try await client(transport).platformOptions(for: stop)
        #expect(options.count == 10 && options.allSatisfy { $0.directions.isEmpty })
    }
}
