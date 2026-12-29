import Foundation
import Testing
@testable import DeparturesCore

@Suite struct TransitousResponsesTests {
    @Test func edgeCasesKeepOnlyUsableDepartures() throws {
        let d = try TransitousResponses.departures(from: fixture("stoptimes-edge"))
        try #require(d.count == 3)
        #expect(d[0].line == "175" && d[0].isLive)
        #expect(d[0].expected.timeIntervalSince(d[0].scheduled) == 180)
        #expect(d[1].isCancelled && d[1].effectiveTime == d[1].scheduled)
        #expect(d[2].headsign == "Wola")
    }

    @Test func realResponseDecodes() throws {
        let d = try TransitousResponses.departures(from: fixture("stoptimes"))
        #expect(d.count == 60)
        #expect(d.allSatisfy { $0.platformCode == "03" && $0.mode == .bus && $0.stopName == "Pl. Zawiszy" })
        #expect(Set(d.map(\.id)).count == d.count)
    }

    @Test func duplicateDeparturesAreMerged() throws {
        var json = try #require(JSONSerialization.jsonObject(with: fixture("stoptimes")) as? [String: Any])
        let items = try #require(json["stopTimes"] as? [Any])
        json["stopTimes"] = items + items
        let d = try TransitousResponses.departures(from: JSONSerialization.data(withJSONObject: json))
        #expect(d.count == items.count)
    }

    @Test func onlyWarsawNetworkStopsAreOffered() throws {
        let s = try TransitousResponses.stops(from: fixture("stops"))
        #expect(s.contains { $0.name == "Pl. Zawiszy" && $0.town == "Warszawa" })
        #expect(s.allSatisfy { $0.id.hasPrefix("pl-Warszawa_") })
    }

    @Test func repeatedSearchResultsAreMerged() throws {
        let items = try #require(JSONSerialization.jsonObject(with: fixture("stops")) as? [Any])
        let once = try TransitousResponses.stops(from: fixture("stops"))
        let s = try TransitousResponses.stops(from: JSONSerialization.data(withJSONObject: items + items))
        #expect(s == once)
    }

    @Test func metroOnlyStationsAreNotOffered() throws {
        func stop(_ id: String, _ modes: String) -> String {
            #"{"id":"pl-Warszawa_\#(id)","name":"\#(id)","lat":52.2,"lon":21.0\#(modes)}"#
        }
        let json = [
            stop("metro", #","modes":["SUBWAY"]"#), stop("shared", #","modes":["SUBWAY","TRAM","BUS"]"#), stop("unknown", ""),
        ].joined(separator: ",")
        #expect(try TransitousResponses.stops(from: Data("[\(json)]".utf8)).map(\.name) == ["shared", "unknown"])
    }

    @Test func platformsMatchNameAndSortByCode() throws {
        let p = try TransitousResponses.platforms(from: fixture("platforms"), named: "Pl. Zawiszy")
        #expect(p.map(\.code) == ["02", "03", "04", "05", "06", "07", "08", "13", "14", "15"])
        #expect(p.first?.modes == [.bus])
    }

    @Test func malformedItemDoesNotHideTheRest() throws {
        var json = try #require(JSONSerialization.jsonObject(with: fixture("stoptimes")) as? [String: Any])
        let items = try #require(json["stopTimes"] as? [Any])
        json["stopTimes"] = [["mode": 5]] + items
        let d = try TransitousResponses.departures(from: JSONSerialization.data(withJSONObject: json))
        #expect(d.count == items.count)
    }

    @Test func responseWithNoReadableItemsThrows() throws {
        #expect(throws: (any Error).self) {
            try TransitousResponses.departures(from: Data(#"{"stopTimes":[{"mode":5},{"mode":6}]}"#.utf8))
        }
        #expect(try TransitousResponses.departures(from: Data(#"{"stopTimes":[]}"#.utf8)).isEmpty)
    }

    @Test func nonJSONThrows() {
        #expect(throws: (any Error).self) { try TransitousResponses.departures(from: Data("<html>".utf8)) }
    }

    @Test func titleIncludesPlatformOnlyWhenOneIsChosen() {
        let one = StopSelection(stopID: "x", stopName: "Pl. Zawiszy", platformCode: "03", scope: .platform)
        let all = StopSelection(stopID: "x", stopName: "Pl. Zawiszy", platformCode: nil, scope: .all)
        #expect(one.title == "Pl. Zawiszy 03")
        #expect(all.title == "Pl. Zawiszy")
    }
}
