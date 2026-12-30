import DeparturesCore
import SwiftUI

struct NearbyStopsView: View {
    let service: any TransitService
    let onSelect: (StopSelection) -> Void

    private enum Phase {
        case locating, loading
        case failed(String)
        case loaded([NearbyStop], from: Coordinate)
    }

    @State private var phase = Phase.locating
    @State private var attempt = 0
    @State private var finder = LocationFinder()

    var body: some View {
        List {
            switch phase {
            case .locating:
                progress("Finding your location")
            case .loading:
                progress("Finding stops")
            case .failed(let message):
                Text(message).listRowBackground(Color.clear)
                Button("Try again") { attempt += 1 }
            case .loaded(let stops, _) where stops.isEmpty:
                Text("No bus or tram stops within 1.5 km").listRowBackground(Color.clear)
                Button("Try again") { attempt += 1 }
            case .loaded(let stops, let origin):
                ForEach(stops) { nearby in
                    NavigationLink {
                        PlatformPickerView(stop: nearby.stop, origin: origin, service: service, onSelect: onSelect)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(nearby.stop.name)
                            Text(DistanceText.make(nearby.distance)).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Nearby")
        .toolbar {
            if case .loaded(let stops, let origin) = phase, !stops.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        NearbyMapView(stops: stops, origin: origin, service: service, onSelect: onSelect)
                    } label: {
                        Label("Show map", systemImage: "map")
                    }
                }
            }
        }
        .task(id: attempt) { await load() }
    }

    private func progress(_ text: String) -> some View {
        VStack {
            ProgressView()
            Text(text).font(.footnote).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .listRowBackground(Color.clear)
    }

    private func load() async {
        // Coming back from a stop's platforms or the map keeps the list.
        if case .loaded(let stops, _) = phase, !stops.isEmpty { return }
        phase = .locating
        do {
            let origin = try await finder.find()
            phase = .loading
            phase = .loaded(try await service.nearbyStops(around: origin), from: origin)
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed(message(for: error))
        }
    }

    private func message(for error: any Error) -> String {
        switch error {
        case LocationFinder.Failure.denied:
            "Location is off for this app. Turn it on in Settings, under Privacy & Security, or search by name."
        case LocationFinder.Failure.imprecise:
            "Turn on Precise Location for this app in Settings, or search by name."
        case LocationFinder.Failure.notFound:
            "Can't find your location"
        case is TransitError:
            "Can't load stops"
        default:
            "Can't find your location"
        }
    }
}
