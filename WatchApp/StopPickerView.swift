import DeparturesCore
import SwiftUI

struct StopPickerView: View {
    let service: any TransitService
    let onSelect: (StopSelection) -> Void

    private enum Phase {
        case idle, searching, failed
        case results([StopSearchResult])
    }

    private struct Search: Equatable {
        var text = ""
        var attempt = 0
    }

    @State private var search = Search()
    @State private var phase = Phase.idle

    var body: some View {
        NavigationStack {
            List {
                NavigationLink {
                    NearbyStopsView(service: service, onSelect: onSelect)
                } label: {
                    Label("Nearby stops", systemImage: "location.fill")
                }
                TextField("Stop name", text: $search.text)
                switch phase {
                case .idle:
                    EmptyView()
                case .searching:
                    ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
                case .failed:
                    Text("Can't search").listRowBackground(Color.clear)
                    Button("Try again") { search.attempt += 1 }
                case .results(let stops) where stops.isEmpty:
                    Text("No stops found").listRowBackground(Color.clear)
                case .results(let stops):
                    ForEach(stops) { stop in
                        NavigationLink(value: stop) {
                            VStack(alignment: .leading) {
                                Text(stop.name)
                                if let town = stop.town {
                                    Text(town).font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Find stop")
            .navigationDestination(for: StopSearchResult.self) { stop in
                PlatformPickerView(stop: stop, origin: nil, service: service, onSelect: onSelect)
            }
        }
        .task(id: search) { await run() }
    }

    private func run() async {
        guard search.text.trimmingCharacters(in: .whitespaces).count >= 2 else {
            phase = .idle
            return
        }
        do {
            try await Task.sleep(for: .milliseconds(400))
            phase = .searching
            let stops = try await service.searchStops(search.text)
            try Task.checkCancellation()
            phase = .results(stops)
        } catch is CancellationError {
            // A newer search has replaced this one.
        } catch {
            if !Task.isCancelled { phase = .failed }
        }
    }
}
