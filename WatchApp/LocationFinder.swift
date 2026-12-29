import CoreLocation
import DeparturesCore

/// Finds the watch's position once, when asked.
@MainActor final class LocationFinder {
    enum Failure: Error {
        case denied, imprecise, notFound
    }

    private static let goodAccuracy: CLLocationAccuracy = 50
    private static let usableAccuracy: CLLocationAccuracy = 500
    private static let patience = 15

    private var best: CLLocation?
    private var isWaitingForPermission = false

    func find() async throws -> Coordinate {
        best = nil
        isWaitingForPermission = false
        // Asks for permission if needed. Location use ends with the session.
        let session = CLServiceSession(authorization: .whenInUse)
        defer { session.invalidate() }

        return try await withThrowingTaskGroup(of: Coordinate.self) { group in
            group.addTask { try await self.waitForGoodLocation() }
            group.addTask { try await self.settleForUsableLocation() }
            defer { group.cancelAll() }
            guard let coordinate = try await group.next() else { throw Failure.notFound }
            return coordinate
        }
    }

    private func waitForGoodLocation() async throws -> Coordinate {
        for try await update in CLLocationUpdate.liveUpdates() {
            if update.authorizationDenied || update.authorizationDeniedGlobally || update.authorizationRestricted {
                throw Failure.denied
            }
            isWaitingForPermission = update.authorizationRequestInProgress
            if update.accuracyLimited { throw Failure.imprecise }
            // The first position can be an old one.
            guard let location = update.location, location.horizontalAccuracy >= 0,
                  location.timestamp.timeIntervalSinceNow > -30 else { continue }
            if location.horizontalAccuracy <= Self.goodAccuracy { return Coordinate(location) }
            if location.horizontalAccuracy < best?.horizontalAccuracy ?? .infinity { best = location }
        }
        throw CancellationError()
    }

    private func settleForUsableLocation() async throws -> Coordinate {
        var waited = 0
        while waited < Self.patience {
            try await Task.sleep(for: .seconds(1))
            if !isWaitingForPermission { waited += 1 }
        }
        guard let best, best.horizontalAccuracy <= Self.usableAccuracy else { throw Failure.notFound }
        return Coordinate(best)
    }
}

private extension Coordinate {
    init(_ location: CLLocation) {
        self.init(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
    }
}
