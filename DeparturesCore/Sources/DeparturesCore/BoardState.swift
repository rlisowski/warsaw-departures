import Foundation

public struct BoardRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let line: String
    public let headsign: String
    public let timeText: String
    public let mode: TransitMode
    public let showsLive: Bool
    public let isCancelled: Bool
    /// Set only when all of a stop's platforms are shown together.
    public let platformCode: String?

    public var accessibilityLabel: String {
        var parts = ["\(mode == .bus ? "Bus" : "Tram") \(line) to \(headsign)", timeText]
        if isCancelled { parts.append("cancelled") }
        if showsLive { parts.append("live") }
        if let platformCode { parts.append("platform \(platformCode)") }
        return parts.joined(separator: ", ")
    }

    init(_ departure: Departure, showsPlatform: Bool, isFresh: Bool, now: Date) {
        id = departure.id
        line = departure.line
        headsign = departure.headsign
        timeText = DepartureText.time(departure.effectiveTime, now: now)
        mode = departure.mode
        showsLive = departure.isLive && isFresh && !departure.isCancelled
        isCancelled = departure.isCancelled
        platformCode = showsPlatform ? departure.platformCode : nil
    }
}

public enum BoardProblem: Equatable, Sendable {
    case unreachable, stopNotFound
}

public enum BoardState: Equatable, Sendable {
    case chooseStop, loading, empty, unreachable, stopNotFound
    case departures(rows: [BoardRow], notice: String?)

    /// Older data is labelled with its age and no longer counts as live.
    static let freshness: TimeInterval = 120

    public static func make(
        selection: StopSelection?, snapshot: DepartureSnapshot?, problem: BoardProblem?, now: Date
    ) -> BoardState {
        guard let selection else { return .chooseStop }
        if problem == .stopNotFound { return .stopNotFound }
        guard let snapshot else { return problem == nil ? .loading : .unreachable }

        let isFresh = now.timeIntervalSince(snapshot.fetchedAt) <= freshness
        let upcoming = snapshot.departures
            .filter { $0.effectiveTime >= now }
            .sorted { $0.effectiveTime < $1.effectiveTime }
        if upcoming.isEmpty {
            // Old data running out doesn't mean that nothing is coming.
            if problem != nil { return .unreachable }
            return isFresh ? .empty : .loading
        }
        return .departures(
            rows: upcoming.map { BoardRow($0, showsPlatform: selection.scope == .all, isFresh: isFresh, now: now) },
            notice: isFresh && problem == nil ? nil : DepartureText.age(since: snapshot.fetchedAt, now: now)
        )
    }
}
