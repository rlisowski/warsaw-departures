import Foundation

/// What the watch face shows from `date` until the next moment.
public struct WidgetMoment: Equatable, Sendable {
    public let date: Date
    /// At most three departures, soonest first.
    public let next: [Departure]
    /// Set once the data is old enough to need a warning.
    public let updatedText: String?

    public init(date: Date, next: [Departure], updatedText: String?) {
        self.date = date
        self.next = next
        self.updatedText = updatedText
    }
}

public enum WidgetTimeline {
    private static let oldAge: TimeInterval = 2 * 60 * 60
    private static let limit = 60

    public static func moments(snapshot: DepartureSnapshot, now: Date) -> [WidgetMoment] {
        let upcoming = snapshot.departures
            .filter { !$0.isCancelled && $0.expected >= now }
            .sorted { $0.expected < $1.expected }
        var dates = Set(upcoming.map { $0.expected + 1 })
        let becomesOld = snapshot.fetchedAt + oldAge
        if becomesOld > now, let last = dates.max(), becomesOld < last { dates.insert(becomesOld) }
        dates.insert(now)

        return dates.sorted().prefix(limit).map { date in
            WidgetMoment(
                date: date,
                next: Array(upcoming.lazy.filter { $0.expected >= date }.prefix(3)),
                updatedText: date >= becomesOld ? "Updated \(DepartureText.clock(snapshot.fetchedAt))" : nil
            )
        }
    }

    /// watchOS treats this as a request and decides the actual time itself.
    public static func reloadDate(moments: [WidgetMoment], fetchSucceeded: Bool, now: Date) -> Date {
        let soonest = now + 15 * 60
        guard fetchSucceeded, let last = moments.last else { return soonest }
        return max(soonest, min(now + 60 * 60, last.date))
    }
}
