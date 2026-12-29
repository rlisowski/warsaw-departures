import Foundation
import Observation

/// Owns the chosen stop and keeps its departures up to date.
@MainActor @Observable public final class DepartureBoard {
    public private(set) var selection: StopSelection?
    public private(set) var snapshot: DepartureSnapshot?
    public private(set) var problem: BoardProblem?

    @ObservationIgnored private let service: any TransitService
    @ObservationIgnored private let store: SharedStore
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let onSelectionChange: @MainActor () -> Void
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    /// Increases with every stop change, so replies for an earlier stop can be recognised.
    @ObservationIgnored private var generation = 0

    public init(
        service: any TransitService, store: SharedStore,
        now: @escaping @Sendable () -> Date, onSelectionChange: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.store = store
        self.now = now
        self.onSelectionChange = onSelectionChange
        selection = store.loadSelection()
        snapshot = store.loadSnapshot()
    }

    public func state(at now: Date) -> BoardState {
        .make(selection: selection, snapshot: snapshot, problem: problem, now: now)
    }

    /// Joins the refresh already under way, if there is one.
    public func refresh() async {
        if let refreshTask { return await refreshTask.value }
        guard let selection else { return }
        let generation = generation
        // Not tied to the caller, so leaving the app mid-request doesn't affect the next refresh.
        let task = Task { await load(selection, generation: generation) }
        refreshTask = task
        await task.value
    }

    public func select(_ newSelection: StopSelection) async throws {
        try store.saveSelection(newSelection)
        generation += 1
        refreshTask?.cancel()
        refreshTask = nil
        selection = newSelection
        snapshot = nil
        problem = nil
        onSelectionChange()
        await refresh()
    }

    /// Refreshes until the surrounding task is cancelled.
    public func runRefreshLoop(sleep: @Sendable (Duration) async throws -> Void) async {
        // The widget may have fetched departures while the app was in the background.
        if let saved = store.loadSnapshot(), saved.fetchedAt > snapshot?.fetchedAt ?? .distantPast {
            snapshot = saved
        }
        while !Task.isCancelled {
            await refresh()
            guard !Task.isCancelled else { return }
            do {
                try await sleep(problem == nil ? .seconds(30) : .seconds(60))
            } catch {
                return
            }
        }
    }

    private func load(_ selection: StopSelection, generation: Int) async {
        let result: Result<[Departure], any Error>
        do {
            result = .success(try await service.departures(for: selection))
        } catch {
            result = .failure(error)
        }
        guard generation == self.generation else { return }
        refreshTask = nil

        switch result {
        case .success(let departures):
            let fresh = DepartureSnapshot(selection: selection, departures: departures, fetchedAt: now())
            snapshot = fresh
            problem = nil
            // If saving fails, the app still works. Only the offline copy is older.
            try? store.saveSnapshot(fresh)
        case .failure(is CancellationError):
            break
        case .failure(TransitError.stopNotFound):
            problem = .stopNotFound
        case .failure:
            problem = .unreachable
        }
    }
}
