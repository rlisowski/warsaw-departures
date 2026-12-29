import DeparturesCore
import OSLog
import SwiftUI
import WidgetKit

@main
struct WarsawDeparturesApp: App {
    private let service: any TransitService
    @State private var board: DepartureBoard

    init() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        let service = TransitousClient(transport: URLSessionTransport(), appVersion: version)
        self.service = service
        _board = State(initialValue: DepartureBoard(
            service: service, store: Self.makeStore(), now: { Date() },
            onSelectionChange: { WidgetCenter.shared.reloadTimelines(ofKind: "NextDepartures") }))
    }

    var body: some Scene {
        WindowGroup {
            DeparturesView(board: board, service: service)
        }
    }

    private static func makeStore() -> SharedStore {
        do {
            return try .appGroup()
        } catch {
            // The app still works with private storage, but the widget can't see the chosen stop.
            Logger(subsystem: "io.github.rlisowski.warsawdepartures", category: "storage")
                .error("App Group is unavailable. The widget won't show departures.")
            return SharedStore(directory: .documentsDirectory)
        }
    }
}
