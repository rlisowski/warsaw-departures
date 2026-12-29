import DeparturesCore
import SwiftUI

struct DeparturesView: View {
    let board: DepartureBoard
    let service: any TransitService

    @Environment(\.scenePhase) private var scenePhase
    @State private var isChoosingStop = false
    @State private var saveFailed = false

    var body: some View {
        NavigationStack {
            TimelineView(BoardSchedule()) { context in
                BoardContent(
                    state: board.state(at: context.date),
                    updatedText: board.snapshot.map { DepartureText.updated($0.fetchedAt, now: context.date) },
                    isRefreshing: board.isRefreshing,
                    chooseStop: { isChoosingStop = true },
                    retry: { Task { await board.refresh() } }
                )
            }
            .navigationTitle(board.selection?.title ?? "Departures")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Also below the list, but that can be more than a hundred rows away.
                if board.selection != nil {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Change stop", systemImage: "mappin.and.ellipse") { isChoosingStop = true }
                    }
                }
            }
        }
        .sheet(isPresented: $isChoosingStop) {
            StopPickerView(service: service) { selection in
                isChoosingStop = false
                Task {
                    do {
                        try await board.select(selection)
                    } catch {
                        saveFailed = true
                    }
                }
            }
        }
        .alert("Couldn't save your stop", isPresented: $saveFailed) {}
        .task(id: scenePhase) {
            guard scenePhase == .active else { return board.didLeaveForeground() }
            await board.runRefreshLoop { try await Task.sleep(for: $0) }
        }
    }
}

/// Every second while in use, and every minute while the screen is dimmed.
private struct BoardSchedule: TimelineSchedule {
    func entries(from start: Date, mode: TimelineScheduleMode) -> some Sequence<Date> {
        let step: TimeInterval = mode == .lowFrequency ? 60 : 1
        let first = (start.timeIntervalSinceReferenceDate / step).rounded(.down) * step
        return sequence(first: Date(timeIntervalSinceReferenceDate: first)) { $0 + step }
    }
}

struct BoardContent: View {
    let state: BoardState
    let updatedText: String?
    let isRefreshing: Bool
    let chooseStop: () -> Void
    let retry: () -> Void

    var body: some View {
        switch state {
        case .chooseStop:
            List {
                Section {
                    Button("Choose a stop", systemImage: "magnifyingglass", action: chooseStop)
                } footer: {
                    CreditsView()
                }
            }
        case .loading:
            ProgressView()
        case .departures(let rows, let notice):
            List {
                if let notice {
                    Label(notice, systemImage: "clock.arrow.circlepath")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .listRowBackground(Color.clear)
                }
                ForEach(rows) { DepartureRow(row: $0) }
                footer
            }
        case .empty:
            messageList("No departures found")
        case .unreachable:
            messageList("Can't load departures", action: "Try again", perform: retry, isBusy: isRefreshing)
        case .stopNotFound:
            messageList("This stop is no longer available", action: "Choose stop again", perform: chooseStop, showsFooter: false)
        }
    }

    private func messageList(
        _ message: String, action: String? = nil, perform: @escaping () -> Void = {},
        isBusy: Bool = false, showsFooter: Bool = true
    ) -> some View {
        List {
            Text(message).listRowBackground(Color.clear)
            if let action {
                Button(action: perform) {
                    HStack {
                        Text(action)
                        if isBusy {
                            Spacer()
                            ProgressView().fixedSize()
                        }
                    }
                }
                .disabled(isBusy)
            }
            if showsFooter { footer } else { CreditsView().listRowBackground(Color.clear) }
        }
    }

    private var footer: some View {
        Section {
            Button("Change stop", systemImage: "mappin.and.ellipse", action: chooseStop)
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if let updatedText { Text(updatedText) }
                CreditsView()
            }
        }
    }
}

private struct CreditsView: View {
    var body: some View {
        Text(verbatim: "Data: Transitous, ZTM Warszawa, © OpenStreetMap contributors. transitous.org/sources")
            .font(.caption2)
            .foregroundStyle(.secondary)
    }
}

#if DEBUG
@MainActor private func board(_ state: BoardState) -> some View {
    NavigationStack {
        BoardContent(state: state, updatedText: "Updated 22:54", isRefreshing: false, chooseStop: {}, retry: {})
            .navigationTitle("Pl. Zawiszy 03")
    }
}

private func previewDepartures(age: TimeInterval) -> BoardState {
    let selection = StopSelection(stopID: "1", stopName: "Pl. Zawiszy", platformCode: nil, scope: .all)
    func trip(_ line: String, _ headsign: String, _ minutes: Double, live: Bool = false, cancelled: Bool = false) -> Departure {
        let time = Date.now + minutes * 60
        return Departure(
            id: line, line: line, headsign: headsign, mode: .bus, scheduled: time, expected: time, isLive: live,
            isCancelled: cancelled, platformID: "1", platformCode: "03", stopName: "Pl. Zawiszy")
    }
    let snapshot = DepartureSnapshot(selection: selection, departures: [
        trip("175", "Pl. Piłsudskiego", 3.5, live: true),
        trip("158", "Witolin", 4.5, cancelled: true),
        trip("517", "Zjazd do zajezdni Żoliborz przez Centrum", 25),
    ], fetchedAt: .now - age)
    return .make(selection: selection, snapshot: snapshot, problem: nil, now: .now)
}

#Preview("Departures") { board(previewDepartures(age: 0)) }
#Preview("Old data") { board(previewDepartures(age: 720)) }
#Preview("Largest text") { board(previewDepartures(age: 0)).dynamicTypeSize(.accessibility3) }
#Preview("Choose stop") { board(.chooseStop) }
#Preview("Loading") { board(.loading) }
#Preview("Empty") { board(.empty) }
#Preview("Unreachable") { board(.unreachable) }
#Preview("Stop not found") { board(.stopNotFound) }
#endif
