import Foundation
import Testing
@testable import DeparturesCore

@Suite struct BoardStateTests {
    let now = warsaw("2026-12-29 22:54:00")
    var bus: Departure { Sample.departure(at: now + 180, live: true) }
    var gone: Departure { Sample.departure(at: now - 60) }

    func state(_ departures: [Departure]?, age: TimeInterval = 0, problem: BoardProblem? = nil,
               selection: StopSelection? = Sample.one) -> BoardState {
        let snapshot = departures.map {
            Sample.snapshot($0, for: selection ?? Sample.one, fetchedAt: now - age)
        }
        return .make(selection: selection, snapshot: snapshot, problem: problem, now: now)
    }

    func rows(_ state: BoardState) throws -> (rows: [BoardRow], notice: String?) {
        guard case let .departures(rows, notice) = state else {
            Issue.record("Expected departures, got \(state)")
            throw CancellationError()
        }
        return (rows, notice)
    }

    @Test func withoutDepartures() {
        #expect(state(nil, selection: nil) == .chooseStop)
        #expect(state(nil) == .loading)
        #expect(state(nil, problem: .unreachable) == .unreachable)
        #expect(state(nil, problem: .stopNotFound) == .stopNotFound)
        #expect(state([bus], problem: .stopNotFound) == .stopNotFound)
    }

    @Test func whenEverythingHasLeft() {
        #expect(state([gone], age: 120) == .empty)
        #expect(state([], age: 0) == .empty)
        #expect(state([gone], age: 121) == .loading)
        #expect(state([gone], age: 10, problem: .unreachable) == .unreachable)
        #expect(state([gone], age: 900, problem: .unreachable) == .unreachable)
    }

    @Test func freshDataShowsLive() throws {
        let result = try rows(state([bus], age: 120))
        #expect(result.notice == nil)
        #expect(result.rows.first?.showsLive == true)
    }

    @Test func oldDataIsLabelledAndNotLive() throws {
        let result = try rows(state([bus], age: 121))
        #expect(result.notice == "Updated 2 min ago")
        #expect(result.rows.first?.showsLive == false)
    }

    @Test func failedRefreshIsLabelled() throws {
        let result = try rows(state([bus], age: 30, problem: .unreachable))
        #expect(result.notice == "Updated just now")
        #expect(result.rows.first?.showsLive == true)
    }

    @Test func sortsByEffectiveTimeAndDropsPast() throws {
        let cancelled = Sample.departure("1", at: now + 900, scheduled: now + 60, cancelled: true)
        let atNow = Sample.departure("2", at: now), justGone = Sample.departure("3", at: now - 1)
        #expect(try rows(state([bus, justGone, cancelled, atNow])).rows.map(\.line) == ["2", "1", "175"])
    }

    @Test func cancelledIsNeverLive() throws {
        let trip = Sample.departure(at: now + 180, live: true, cancelled: true)
        let row = try #require(try rows(state([trip])).rows.first)
        #expect(row.isCancelled && !row.showsLive)
    }

    @Test func platformShownOnlyForAll() throws {
        #expect(try rows(state([bus])).rows.first?.platformCode == nil)
        #expect(try rows(state([bus], selection: Sample.all)).rows.first?.platformCode == "03")
    }

    @Test func accessibilityLabels() throws {
        let tram = Sample.departure("22", to: "Wiatraczna", mode: .tram, at: now + 900, cancelled: true)
        #expect(try rows(state([bus, tram])).rows.map(\.accessibilityLabel) == [
            "Bus 175 to Pl. Piłsudskiego, 3 min, live", "Tram 22 to Wiatraczna, 23:09, cancelled",
        ])
        #expect(try rows(state([bus], selection: Sample.all)).rows.first?.accessibilityLabel
            == "Bus 175 to Pl. Piłsudskiego, 3 min, live, platform 03")
    }
}
