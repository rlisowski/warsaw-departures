import DeparturesCore
import MapKit
import SwiftUI

/// Shows the nearby stops, then the platforms of the stop that was tapped.
struct NearbyMapView: View {
    let stops: [NearbyStop]
    let origin: Coordinate
    let service: any TransitService
    let onSelect: (StopSelection) -> Void

    private enum Pin: Hashable {
        case stop(NearbyStop), platform(PlatformOption)
    }

    private enum Phase {
        case loading, failed
        case loaded([PlatformOption])
    }

    private struct Request: Equatable {
        var stop: NearbyStop?
        var attempt = 0
    }

    @State private var camera: MapCameraPosition
    @State private var request = Request()
    @State private var phase = Phase.loading
    @State private var card: PlatformOption?

    init(stops: [NearbyStop], origin: Coordinate, service: any TransitService, onSelect: @escaping (StopSelection) -> Void) {
        self.stops = stops
        self.origin = origin
        self.service = service
        self.onSelect = onSelect
        _camera = State(initialValue: Self.camera(stops: stops, origin: origin))
    }

    var body: some View {
        MapReader { map in
            Map(position: $camera) {
                UserAnnotation()
                if let platforms {
                    ForEach(platforms, content: pin)
                } else {
                    ForEach(stops, content: pin)
                }
            }
            // MapKit's own selection confuses overlapping pins, and the user's dot takes their taps.
            .onTapGesture { open(nearest(to: $0, on: map)) }
        }
        // Apple's own stops would get mixed up with these.
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        // Keeps whole pins on screen and clear of the title.
        .safeAreaPadding(EdgeInsets(top: 16, leading: 12, bottom: 8, trailing: 12))
        .overlay(alignment: .bottom) { status }
        .navigationTitle(request.stop?.stop.name ?? "Map")
        .navigationBarBackButtonHidden(request.stop != nil)
        .toolbar {
            if request.stop != nil {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Back to stops", systemImage: "chevron.backward", action: showStops)
                }
            }
        }
        .task(id: request) { await load() }
        .sheet(item: $card) { option in
            PlatformCard(option: option) {
                onSelect(StopSelection(
                    stopID: option.id, stopName: option.platform.stopName,
                    platformCode: option.platform.code, scope: .platform))
            }
        }
    }

    private func pin(for nearby: NearbyStop) -> some MapContent {
        // MapKit ignores accessibility labels on markers, so the distance is part of the title.
        Marker(
            "\(nearby.stop.name), \(DistanceText.make(nearby.distance))", systemImage: "signpost.right.fill",
            coordinate: CLLocationCoordinate2D(nearby.stop.coordinate))
            .tint(Color.pin)
    }

    private func pin(for option: PlatformOption) -> some MapContent {
        Annotation(option.spokenText, coordinate: CLLocationCoordinate2D(option.platform.coordinate)) {
            PlatformPin(option: option, isSelected: card == option)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { open(.platform(option)) }
        }
        .annotationTitles(.hidden)
    }

    private func open(_ pin: Pin?) {
        switch pin {
        case .stop(let nearby):
            // Clears the previous stop's platforms at once. The new attempt also reloads a stop that is tapped again.
            phase = .loading
            request = Request(stop: nearby, attempt: request.attempt + 1)
        case .platform(let option): card = option
        case nil: break
        }
    }

    private func nearest(to tap: CGPoint, on map: MapProxy) -> Pin? {
        func distance(to coordinate: Coordinate, raised: CGFloat = 0) -> CGFloat {
            guard let point = map.convert(CLLocationCoordinate2D(coordinate), to: .local) else { return .infinity }
            return hypot(point.x - tap.x, point.y - raised - tap.y)
        }
        let pins: [(pin: Pin, distance: CGFloat)] = if let platforms {
            platforms.map { (.platform($0), distance(to: $0.platform.coordinate)) }
        } else {
            // A marker's balloon is above its point.
            stops.map { (.stop($0), distance(to: $0.stop.coordinate, raised: 18)) }
        }
        return pins.filter { $0.distance <= 26 }.min { $0.distance < $1.distance }?.pin
    }

    private var platforms: [PlatformOption]? {
        if request.stop != nil, case .loaded(let options) = phase { options } else { nil }
    }

    @ViewBuilder private var status: some View {
        if request.stop != nil {
            switch phase {
            case .loading:
                ProgressView().frame(width: 32, height: 32).background(.black.opacity(0.7), in: .circle)
            case .failed:
                VStack {
                    Text("Can't load this stop").font(.footnote)
                    Button("Try again") { request.attempt += 1 }
                }
                .padding(8)
                .background(.black.opacity(0.8), in: .rect(cornerRadius: 16))
            case .loaded:
                EmptyView()
            }
        }
    }

    private func showStops() {
        request.stop = nil
        withAnimation { camera = Self.camera(stops: stops, origin: origin) }
    }

    private func load() async {
        guard let nearby = request.stop else { return }
        phase = .loading
        do {
            let options = try await service.platformOptions(for: nearby.stop)
            // Another stop may have been tapped in the meantime.
            guard !Task.isCancelled, request.stop == nearby else { return }
            withAnimation {
                phase = .loaded(options)
                camera = Self.camera(platforms: options, of: nearby, origin: origin)
            }
        } catch {
            guard !Task.isCancelled, request.stop == nearby else { return }
            phase = .failed
        }
    }

    private static func camera(stops: [NearbyStop], origin: Coordinate) -> MapCameraPosition {
        camera(MapFrame.fitting([origin] + stops.map(\.stop.coordinate), minimumMetres: 300))
    }

    private static func camera(
        platforms: [PlatformOption], of nearby: NearbyStop, origin: Coordinate
    ) -> MapCameraPosition {
        let coordinates = platforms.map(\.platform.coordinate) + (nearby.distance <= 500 ? [origin] : [])
        return camera(MapFrame.fitting(coordinates, minimumMetres: 200))
    }

    private static func camera(_ frame: MapFrame?) -> MapCameraPosition {
        guard let frame else { return .automatic }
        return .region(MKCoordinateRegion(
            center: CLLocationCoordinate2D(frame.center),
            latitudinalMeters: frame.latitudeMetres, longitudinalMeters: frame.longitudeMetres))
    }
}

private struct PlatformPin: View {
    let option: PlatformOption
    let isSelected: Bool

    var body: some View {
        Text(option.platform.code)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(isSelected ? .black : .white)
            .frame(width: 32, height: 32)
            .background(isSelected ? Color.white : .pin, in: .circle)
            .overlay { Circle().stroke(.white) }
            .accessibilityLabel(option.spokenText)
    }
}

private struct PlatformCard: View {
    let option: PlatformOption
    let choose: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(option.platform.code).font(.title2.bold())
                    Text(option.modeNames).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                ForEach(option.directions, id: \.self) { Text($0).font(.footnote) }
                Button("Choose", action: choose)
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private extension Color {
    /// Red, because the user's own position is blue.
    static let pin = Color(red: 0.8, green: 0.1, blue: 0.15)
}

private extension PlatformOption {
    /// "Platform 03, bus, 175 to Pl. Piłsudskiego".
    var spokenText: String {
        (["Platform \(platform.code)", modeNames.lowercased()] + directions.map { $0.replacing(" → ", with: " to ") })
            .joined(separator: ", ")
    }
}

private extension StopSearchResult {
    var coordinate: Coordinate { Coordinate(latitude: latitude, longitude: longitude) }
}

private extension CLLocationCoordinate2D {
    init(_ coordinate: Coordinate) {
        self.init(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }
}
