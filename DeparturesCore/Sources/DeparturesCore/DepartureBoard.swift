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
    @ObservationIgnored private let reloadWidget: @MainActor () -> Void
    private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var hasNewDataForWidget = false
    /// Increases when a request is abandoned, so its reply can be recognised and ignored.
    @ObservationIgnored private var generation = 0

    public init(
        service: any TransitService, store: SharedStore,
        now: @escaping @Sendable () -> Date, reloadWidget: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.store = store
        self.now = now
        self.reloadWidget = reloadWidget
        selection = store.loadSelection()
        snapshot = store.loadSnapshot()
    }

    public var isRefreshing: Bool { refreshTask != nil }

    public func state(at now: Date) -> BoardState {
        .make(selection: selection, snapshot: snapshot, problem: problem, now: now)
    }

    /// Joins the refresh already under way, if there is one.
    public func refresh() async {
        if let refreshTask { return await refreshTask.value }
        guard let selection else { return }
        let generation = generation
        let task = Task { await load(selection, generation: generation) }
        refreshTask = task
        await task.value
    }

    public func select(_ newSelection: StopSelection) async throws {
        try store.saveSelection(newSelection)
        abandonRefresh()
        selection = newSelection
        snapshot = nil
        problem = nil
        reloadWidget()
        await refresh()
    }

    /// Passes new departures on to the widget, once per visit because watchOS limits widget updates.
    public func didLeaveForeground() {
        guard hasNewDataForWidget else { return }
        hasNewDataForWidget = false
        reloadWidget()
    }

    /// Refreshes until the surrounding task is cancelled.
    public func runRefreshLoop(sleep: @Sendable (Duration) async throws -> Void) async {
        // A request left over from the last visit may be stuck on a lost connection.
        abandonRefresh()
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

    private func abandonRefresh() {
        generation += 1
        refreshTask?.cancel()
        refreshTask = nil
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
            hasNewDataForWidget = true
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
