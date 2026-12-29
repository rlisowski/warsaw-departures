import Foundation
import Synchronization
import Testing
@testable import DeparturesCore

/// Each departures request waits until the test answers it.
@MainActor final class FakeService: TransitService {
    typealias Reply = Result<[Departure], any Error>
    private(set) var requested: [StopSelection] = []
    private var waiting: [(StopSelection, CheckedContinuation<[Departure], any Error>)] = []
    var automatic: Reply?

    nonisolated func searchStops(_ query: String) async throws -> [StopSearchResult] { [] }
    nonisolated func nearbyStops(around coordinate: Coordinate) async throws -> [NearbyStop] { [] }
    nonisolated func platformOptions(for stop: StopSearchResult) async throws -> [PlatformOption] { [] }

    func departures(for selection: StopSelection) async throws -> [Departure] {
        requested.append(selection)
        if let automatic { return try automatic.get() }
        return try await withCheckedThrowingContinuation { waiting.append((selection, $0)) }
    }

    func answer(_ selection: StopSelection, with reply: Reply) {
        guard let index = waiting.firstIndex(where: { $0.0 == selection }) else {
            Issue.record("No request is waiting for \(selection.title)")
            return
        }
        waiting.remove(at: index).1.resume(with: reply)
    }

    func waitForRequests(_ count: Int) async {
        for _ in 0..<10_000 where requested.count < count { await Task.yield() }
        #expect(requested.count == count)
    }
}

@MainActor @Suite struct DepartureBoardTests {
    let now = warsaw("2026-12-29 22:54:00")
    let service = FakeService()
    let store: SharedStore
    let bus: Departure

    init() throws {
        store = SharedStore(directory: try temporaryDirectory())
        bus = Sample.departure(at: now + 180)
    }

    func board(reloadWidget: @escaping @MainActor () -> Void = {}) -> DepartureBoard {
        DepartureBoard(service: service, store: store, now: { [now] in now }, reloadWidget: reloadWidget)
    }

    @Test func restoresSavedData() throws {
        let saved = Sample.snapshot([bus], fetchedAt: now)
        try store.saveSelection(Sample.one)
        try store.saveSnapshot(saved)
        let board = board()
        #expect(board.selection == Sample.one)
        #expect(board.snapshot == saved)
        #expect(service.requested.isEmpty)
    }

    @Test func refreshWithoutSelectionDoesNothing() async {
        let board = board()
        await board.refresh()
        #expect(service.requested.isEmpty)
        #expect(board.state(at: now) == .chooseStop)
    }

    @Test func failureKeepsDeparturesAndSuccessClearsProblem() async throws {
        try store.saveSelection(Sample.one)
        let board = board()
        service.automatic = .success([bus])
        await board.refresh()
        #expect(board.snapshot?.departures == [bus])
        #expect(store.loadSnapshot() == board.snapshot)

        service.automatic = .failure(TransitError.unreachable)
        await board.refresh()
        #expect(board.snapshot?.departures == [bus])
        #expect(board.problem == .unreachable)

        service.automatic = .success([bus])
        await board.refresh()
        #expect(board.problem == nil)
    }

    @Test(arguments: [
        (TransitError.badStatus(404), BoardProblem.unreachable),
        (.unreadableResponse, .unreachable),
        (.stopNotFound, .stopNotFound),
    ])
    func errorsBecomeProblems(error: TransitError, problem: BoardProblem) async throws {
        try store.saveSelection(Sample.one)
        let board = board()
        service.automatic = .failure(error)
        await board.refresh()
        #expect(board.problem == problem)
    }

    @Test func expiredDataPlusFailure() async throws {
        try store.saveSelection(Sample.one)
        try store.saveSnapshot(Sample.snapshot([Sample.departure(at: now - 60)], fetchedAt: now - 3600))
        let board = board()
        service.automatic = .failure(TransitError.unreachable)
        await board.refresh()
        #expect(board.state(at: now) == .unreachable)
    }

    @Test func reportsWhenItIsRefreshing() async throws {
        try store.saveSelection(Sample.one)
        let board = board()
        #expect(!board.isRefreshing)
        async let refresh: Void = board.refresh()
        await service.waitForRequests(1)
        #expect(board.isRefreshing)
        service.answer(Sample.one, with: .failure(TransitError.unreachable))
        await refresh
        #expect(!board.isRefreshing)
    }

    @Test func oneRefreshAtATime() async throws {
        try store.saveSelection(Sample.one)
        let board = board()
        async let first: Void = board.refresh()
        async let second: Void = board.refresh()
        await service.waitForRequests(1)
        for _ in 0..<100 { await Task.yield() }
        service.answer(Sample.one, with: .success([bus]))
        _ = await (first, second)
        #expect(service.requested.count == 1)
    }

    @Test func lateReplyIsDiscardedAndNewStopDoesNotWait() async throws {
        try store.saveSelection(Sample.one)
        let board = board()
        async let old: Void = board.refresh()
        await service.waitForRequests(1)

        async let change: Void = board.select(Sample.all)
        await service.waitForRequests(2)
        #expect(service.requested.last == Sample.all)
        #expect(board.snapshot == nil)

        service.answer(Sample.one, with: .success([bus]))
        await old
        #expect(board.snapshot == nil)
        #expect(store.loadSnapshot() == nil)

        service.answer(Sample.all, with: .success([]))
        try await change
        #expect(board.snapshot?.selection == Sample.all)
        #expect(store.loadSnapshot()?.selection == Sample.all)
    }

    @Test func changeNotifiesOnceAfterSaving() async throws {
        var seen: [StopSelection?] = []
        let store = store
        let board = board { seen.append(store.loadSelection()) }
        service.automatic = .success([])
        try await board.select(Sample.one)
        #expect(seen == [Sample.one])
    }

    @Test func loopTiming() async throws {
        try store.saveSelection(Sample.one)
        let board = board()
        service.automatic = .success([bus])
        let sleeps = Mutex<[Duration]>([])
        let service = service
        await board.runRefreshLoop { duration in
            let count = sleeps.withLock { $0.append(duration); return $0.count }
            if count == 2 { throw CancellationError() }
            await MainActor.run { service.automatic = .failure(TransitError.unreachable) }
        }
        #expect(sleeps.withLock { $0 } == [.seconds(30), .seconds(60)])
        #expect(service.requested.count == 2)
    }

    @Test func cancelledLoopStopsWithoutProblem() async throws {
        try store.saveSelection(Sample.one)
        let board = board()
        let loop = Task { await board.runRefreshLoop { try await Task.sleep(for: $0) } }
        await service.waitForRequests(1)
        loop.cancel()
        service.answer(Sample.one, with: .failure(CancellationError()))
        await loop.value
        #expect(board.problem == nil)
        #expect(service.requested.count == 1)
    }

    @Test func reactivatingDoesNotInheritAnOldRequest() async throws {
        try store.saveSelection(Sample.one)
        let board = board()
        let first = Task { await board.runRefreshLoop { try await Task.sleep(for: $0) } }
        await service.waitForRequests(1)
        first.cancel()

        let second = Task { await board.runRefreshLoop { _ in throw CancellationError() } }
        await service.waitForRequests(2)
        service.answer(Sample.one, with: .failure(TransitError.unreachable))
        await first.value
        #expect(board.problem == nil)
        service.answer(Sample.one, with: .success([bus]))
        await second.value
        #expect(board.snapshot?.departures == [bus])
    }

    @Test func leavingTheAppUpdatesTheWidgetOnlyAfterNewData() async throws {
        try store.saveSelection(Sample.one)
        var reloads = 0
        let board = board { reloads += 1 }
        service.automatic = .failure(TransitError.unreachable)
        await board.refresh()
        board.didLeaveForeground()
        #expect(reloads == 0)

        service.automatic = .success([bus])
        await board.refresh()
        #expect(reloads == 0)
        board.didLeaveForeground()
        board.didLeaveForeground()
        #expect(reloads == 1)
    }

    @Test func reactivatingUsesNewerWidgetData() async throws {
        try store.saveSelection(Sample.one)
        try store.saveSnapshot(Sample.snapshot([], fetchedAt: now - 7200))
        let board = board()
        let newer = Sample.snapshot([bus], fetchedAt: now - 600)
        try store.saveSnapshot(newer)
        service.automatic = .failure(TransitError.unreachable)
        await board.runRefreshLoop { _ in throw CancellationError() }
        #expect(board.snapshot == newer)
    }
}
