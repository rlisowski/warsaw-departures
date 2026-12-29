import Foundation
import Testing
@testable import DeparturesCore

@Suite struct DepartureTextTests {
    static let now = warsaw("2026-12-29 22:54:00")

    @Test(arguments: [
        ("2026-12-29 22:54:00", "now"),
        ("2026-12-29 22:54:59", "now"),
        ("2026-12-29 22:55:00", "1 min"),
        ("2026-12-29 23:08:59", "14 min"),
        ("2026-12-29 23:09:00", "23:09"),
        ("2026-12-30 04:43:00", "Tomorrow 04:43"),
        ("2026-12-31 04:43:00", "Thu 04:43"),
    ])
    func timeLabel(departure: String, expected: String) {
        #expect(DepartureText.time(warsaw(departure), now: Self.now) == expected)
    }

    @Test func minutesWinOverMidnight() {
        #expect(DepartureText.time(warsaw("2026-12-30 00:02:00"), now: warsaw("2026-12-29 23:55:00")) == "7 min")
    }

    @Test func clocksGoForward() {
        let now = warsaw("2027-03-28 01:55:00"), departure = warsaw("2027-03-28 03:05:00", offset: "+02:00")
        #expect(DepartureText.time(departure, now: now) == "10 min")
    }

    @Test func clocksGoBack() {
        let first = warsaw("2026-10-25 02:30:00", offset: "+02:00"), second = warsaw("2026-10-25 02:30:00")
        #expect(DepartureText.time(second, now: first) == "02:30")
    }

    @Test func deviceTimeZoneIsIgnored() {
        let original = NSTimeZone.default
        NSTimeZone.default = TimeZone(identifier: "America/New_York")!
        defer { NSTimeZone.default = original }
        #expect(DepartureText.time(warsaw("2026-12-29 23:09:00"), now: Self.now) == "23:09")
    }

    @Test func updateTimeNamesTheDayUnlessToday() {
        #expect(DepartureText.updated(warsaw("2026-12-29 20:55:00"), now: Self.now) == "Updated 20:55")
        #expect(DepartureText.updated(warsaw("2026-12-28 20:55:00"), now: Self.now) == "Updated Mon 20:55")
    }

    @Test(arguments: [
        (0, "Updated just now"), (59, "Updated just now"), (60, "Updated 1 min ago"),
        (720, "Updated 12 min ago"), (3599, "Updated 59 min ago"), (10800, "Updated 3 h ago"),
    ])
    func age(seconds: Double, expected: String) {
        #expect(DepartureText.age(since: Self.now.addingTimeInterval(-seconds), now: Self.now) == expected)
    }
}
