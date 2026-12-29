import Foundation

/// The chosen stop and its last departures, shared by the app and the widget.
public struct SharedStore: Sendable {
    private let selectionFile: URL
    private let snapshotFile: URL

    public init(directory: URL) {
        selectionFile = directory.appending(path: "selection.json")
        snapshotFile = directory.appending(path: "snapshot.json")
    }

    public struct AppGroupUnavailable: Error {}

    /// The storage that the app and the widget share.
    public static func appGroup() throws -> SharedStore {
        guard let directory = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.io.github.rlisowski.warsawdepartures")
        else { throw AppGroupUnavailable() }
        return SharedStore(directory: directory)
    }

    public func loadSelection() -> StopSelection? {
        load(selectionFile)
    }

    /// Also deletes the previous stop's departures.
    public func saveSelection(_ selection: StopSelection) throws {
        try save(selection, to: selectionFile)
        try? FileManager.default.removeItem(at: snapshotFile)
    }

    /// Nil unless the departures belong to the chosen stop.
    public func loadSnapshot() -> DepartureSnapshot? {
        guard let snapshot: DepartureSnapshot = load(snapshotFile), snapshot.selection == loadSelection() else { return nil }
        return snapshot
    }

    /// Does nothing if the stop has changed since the departures were requested.
    public func saveSnapshot(_ snapshot: DepartureSnapshot) throws {
        guard snapshot.selection == loadSelection() else { return }
        try save(snapshot, to: snapshotFile)
    }

    private func load<Value: Decodable>(_ file: URL) -> Value? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    private func save(_ value: some Encodable, to file: URL) throws {
        try JSONEncoder().encode(value).write(to: file, options: .atomic)
    }
}
