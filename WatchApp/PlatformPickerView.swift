import DeparturesCore
import SwiftUI

struct PlatformPickerView: View {
    let stop: StopSearchResult
    /// Where the user is, if they searched nearby. Platforms are then sorted by distance.
    let origin: Coordinate?
    let service: any TransitService
    let onSelect: (StopSelection) -> Void

    private enum Phase {
        case loading, failed
        case loaded([PlatformOption])
    }

    @State private var phase = Phase.loading
    @State private var attempt = 0

    var body: some View {
        List {
            switch phase {
            case .loading:
                ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
            case .failed:
                Text("Can't load this stop").listRowBackground(Color.clear)
                Button("Try again") { attempt += 1 }
            case .loaded(let options):
                if let first = options.first {
                    Button("All platforms") {
                        onSelect(StopSelection(stopID: first.id, stopName: stop.name, platformCode: nil, scope: .all))
                    }
                    ForEach(options) { option in
                        Button {
                            onSelect(StopSelection(
                                stopID: option.id, stopName: stop.name,
                                platformCode: option.platform.code, scope: .platform))
                        } label: {
                            PlatformLabel(
                                option: option,
                                distance: origin?.distance(to: option.platform.coordinate))
                        }
                    }
                } else {
                    Text("No bus or tram platforms here").listRowBackground(Color.clear)
                }
            }
        }
        .navigationTitle(stop.name)
        .task(id: attempt) {
            phase = .loading
            do {
                let options = try await service.platformOptions(for: stop)
                phase = .loaded(origin.map(options.sortedByDistance) ?? options)
            } catch {
                if !Task.isCancelled { phase = .failed }
            }
        }
    }
}

private struct PlatformLabel: View {
    let option: PlatformOption
    let distance: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(option.platform.code).font(.headline)
                Text(option.modeNames).font(.footnote).foregroundStyle(.secondary)
                if let distance {
                    Spacer()
                    Text(DistanceText.make(distance)).font(.footnote).foregroundStyle(.secondary)
                }
            }
            ForEach(option.directions, id: \.self) { Text($0).font(.footnote) }
        }
        .accessibilityElement(children: .combine)
    }
}

extension PlatformOption {
    /// "Bus", "Tram" or "Bus, Tram".
    var modeNames: String {
        [(TransitMode.bus, "Bus"), (.tram, "Tram")]
            .filter { platform.modes.contains($0.0) }
            .map(\.1)
            .joined(separator: ", ")
    }
}
