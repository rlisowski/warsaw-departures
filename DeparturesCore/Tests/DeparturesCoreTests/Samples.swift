import Foundation
import Synchronization
@testable import DeparturesCore

/// "2026-12-29 22:54:00", Warsaw winter time unless an offset is given.
func warsaw(_ text: String, offset: String = "+01:00") -> Date {
    try! Date(text.replacing(" ", with: "T") + offset, strategy: .iso8601)
}

enum Sample {
    static let one = StopSelection(stopID: "pl-Warszawa_400103", stopName: "Pl. Zawiszy", platformCode: "03", scope: .platform)
    static let all = StopSelection(stopID: "pl-Warszawa_400103", stopName: "Pl. Zawiszy", platformCode: nil, scope: .all)

    static func departure(
        _ line: String = "175", to headsign: String = "Pl. Piłsudskiego", mode: TransitMode = .bus,
        at expected: Date, scheduled: Date? = nil, live: Bool = false, cancelled: Bool = false
    ) -> Departure {
        let scheduled = scheduled ?? expected
        return Departure(
            id: "\(line)|\(scheduled.timeIntervalSince1970)", line: line, headsign: headsign, mode: mode,
            scheduled: scheduled, expected: expected, isLive: live, isCancelled: cancelled,
            platformID: "pl-Warszawa_400103", platformCode: "03", stopName: "Pl. Zawiszy")
    }

    static func snapshot(_ departures: [Departure], for selection: StopSelection = one, fetchedAt: Date) -> DepartureSnapshot {
        DepartureSnapshot(selection: selection, departures: departures, fetchedAt: fetchedAt)
    }
}

final class Counter: Sendable {
    private let value = Mutex(0)
    func next() -> Int { value.withLock { defer { $0 += 1 }; return $0 } }
}
