import Foundation
import Testing
@testable import DeparturesCore

@Suite struct WidgetTimelineTests {
    let now = warsaw("2026-12-29 22:54:00")

    func moments(_ departures: [Departure], age: TimeInterval = 0) -> [WidgetMoment] {
        WidgetTimeline.moments(snapshot: Sample.snapshot(departures, fetchedAt: now - age), now: now)
    }

    @Test func advancesAfterEachDeparture() {
        let trips = (1...4).map { Sample.departure("\($0)", at: now + Double($0) * 60) }
        let result = moments(trips)
        #expect(result.map(\.date) == [now, now + 61, now + 121, now + 181, now + 241])
        #expect(result.map { $0.next.map(\.line) } == [["1", "2", "3"], ["2", "3", "4"], ["3", "4"], ["4"], []])
    }

    @Test func departuresAtTheSameTimeShareAMoment() {
        let result = moments([Sample.departure("1", at: now + 60), Sample.departure("2", at: now + 60)])
        #expect(result.map(\.date) == [now, now + 61])
    }

    @Test func skipsCancelledAndPast() {
        let result = moments([
            Sample.departure("1", at: now - 60), Sample.departure("2", at: now + 60, cancelled: true),
            Sample.departure("3", at: now + 120),
        ])
        #expect(result.map { $0.next.map(\.line) } == [["3"], []])
    }

    @Test func nothingLeftIsOneEmptyMoment() {
        #expect(moments([]) == [WidgetMoment(date: now, next: [], updatedText: nil)])
    }

    @Test func busyStopStillEndsWithAnEmptyMoment() {
        let result = moments((1...150).map { Sample.departure("\($0)", at: now + Double($0) * 40) })
        #expect(result.count == 151)
        #expect(result.last?.next == [])
    }

    @Test func showsUpdateTimeOnceTwoHoursOld() {
        let result = moments([Sample.departure(at: now + 600)], age: 7140)
        #expect(result.map(\.date) == [now, now + 60, now + 601])
        #expect(result.map(\.updatedText) == [nil, "Updated 20:55", "Updated 20:55"])
    }

    @Test func updateTimeNamesTheDayAfterMidnight() {
        let result = moments([Sample.departure(at: now + 4000), Sample.departure("2", at: now + 7200)], age: 7200)
        #expect(result.map(\.updatedText) == ["Updated 20:54", "Updated Tue 20:54", "Updated Tue 20:54"])
    }

    @Test func reloadTiming() {
        func reload(lastAt minutes: Double, succeeded: Bool = true) -> TimeInterval {
            let last = WidgetMoment(date: now + minutes * 60, next: [], updatedText: nil)
            return WidgetTimeline.reloadDate(moments: [last], fetchSucceeded: succeeded, now: now).timeIntervalSince(now) / 60
        }
        #expect(reload(lastAt: 300) == 60)
        #expect(reload(lastAt: 40) == 40)
        #expect(reload(lastAt: 5) == 15)
        #expect(reload(lastAt: 300, succeeded: false) == 15)
    }
}
