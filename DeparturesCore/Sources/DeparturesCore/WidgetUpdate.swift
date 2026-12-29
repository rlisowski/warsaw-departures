import Foundation

/// The result of one widget refresh.
public enum WidgetUpdate: Equatable, Sendable {
    case chooseStop
    /// Never empty. A moment without departures means there is nothing to show.
    case moments([WidgetMoment], reload: Date)

    public static func make(
        service: any TransitService, store: SharedStore, now: @Sendable () -> Date
    ) async -> WidgetUpdate {
        var succeeded = false
        // The stop can change during a request. If so, start again with the new one.
        for _ in 0..<3 {
            guard let selection = store.loadSelection() else { return .chooseStop }
            if let saved = store.loadSnapshot(), now().timeIntervalSince(saved.fetchedAt) <= BoardState.freshness {
                succeeded = true
                break
            }
            let departures = try? await service.departures(for: selection)
            guard store.loadSelection() == selection else { continue }
            if let departures {
                let fresh = DepartureSnapshot(selection: selection, departures: departures, fetchedAt: now())
                try? store.saveSnapshot(fresh)
                succeeded = true
            }
            break
        }

        let now = now()
        // Only ever returns departures for the stop that is chosen now.
        let moments = store.loadSnapshot().map { WidgetTimeline.moments(snapshot: $0, now: now) }
            ?? [WidgetMoment(date: now, next: [], updatedText: nil)]
        return .moments(moments, reload: WidgetTimeline.reloadDate(moments: moments, fetchSucceeded: succeeded, now: now))
    }
}
