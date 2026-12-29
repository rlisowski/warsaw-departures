import DeparturesCore
import SwiftUI
import WidgetKit

@main
struct NextDeparturesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextDepartures", provider: Provider()) { entry in
            WidgetContent(content: entry.content)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Next departures")
        .description("The next buses and trams from your stop.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

struct Entry: TimelineEntry {
    let date: Date
    let content: WidgetContent.Content
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { .sample }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (Entry) -> Void) {
        guard !context.isPreview, let store = try? SharedStore.appGroup(), store.loadSelection() != nil else {
            return completion(.sample)
        }
        let now = Date()
        let moment = store.loadSnapshot().flatMap { WidgetTimeline.moments(snapshot: $0, now: now).first }
        completion(Entry(date: now, content: moment.map { .moment($0) } ?? .openApp))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<Entry>) -> Void) {
        Task { completion(await makeTimeline()) }
    }

    private func makeTimeline() async -> Timeline<Entry> {
        let store = try? SharedStore.appGroup()
        guard let store, let selection = store.loadSelection() else {
            // The app reloads the widget when a stop is chosen.
            return Timeline(entries: [Entry(date: .now, content: .chooseStop)], policy: .never)
        }

        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        let client = TransitousClient(transport: URLSessionTransport(), appVersion: version)
        let fetched = try? await client.departures(for: selection)
        let now = Date()
        var snapshot = store.loadSnapshot()
        if let fetched {
            let fresh = DepartureSnapshot(selection: selection, departures: fetched, fetchedAt: now)
            try? store.saveSnapshot(fresh)
            snapshot = fresh
        }

        let moments = snapshot.map { WidgetTimeline.moments(snapshot: $0, now: now) } ?? []
        let entries = moments.isEmpty
            ? [Entry(date: now, content: .openApp)]
            : moments.map { Entry(date: $0.date, content: .moment($0)) }
        let reload = WidgetTimeline.reloadDate(moments: moments, fetchSucceeded: fetched != nil, now: now)
        return Timeline(entries: entries, policy: .after(reload))
    }
}

private extension Entry {
    static var sample: Entry {
        let now = Date()
        func trip(_ line: String, _ headsign: String, _ minutes: Double) -> Departure {
            let time = now + minutes * 60
            return Departure(
                id: line, line: line, headsign: headsign, mode: .bus, scheduled: time, expected: time, isLive: false,
                isCancelled: false, platformID: "", platformCode: "03", stopName: "Pl. Zawiszy")
        }
        let trips = [trip("175", "Pl. Piłsudskiego", 3), trip("158", "Witolin", 7), trip("517", "Ursus-Niedźwiadek", 12)]
        return Entry(date: now, content: .moment(WidgetMoment(date: now, next: trips, updatedText: nil)))
    }
}
