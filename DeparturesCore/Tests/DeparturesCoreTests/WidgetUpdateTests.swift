import Foundation
import Testing
@testable import DeparturesCore

@MainActor @Suite struct WidgetUpdateTests {
    let now = warsaw("2026-12-29 22:54:00")
    let service = FakeService()
    let store: SharedStore
    let bus: Departure

    init() throws {
        store = SharedStore(directory: try temporaryDirectory())
        bus = Sample.departure(at: now + 180)
    }

    func update() async -> WidgetUpdate {
        await WidgetUpdate.make(service: service, store: store, now: { [now] in now })
    }

    func lines(_ update: WidgetUpdate) -> [String]? {
        guard case let .moments(moments, _) = update else { return nil }
        return moments.first?.next.map(\.line)
    }

    @Test func withoutStop() async {
        #expect(await update() == .chooseStop)
        #expect(service.requested.isEmpty)
    }

    @Test func fetchesAndSaves() async throws {
        try store.saveSelection(Sample.one)
        service.automatic = .success([bus])
        #expect(lines(await update()) == ["175"])
        #expect(store.loadSnapshot()?.departures == [bus])
    }

    @Test func recentAppDataIsUsedWithoutARequest() async throws {
        try store.saveSelection(Sample.one)
        try store.saveSnapshot(Sample.snapshot([bus], fetchedAt: now - 120))
        #expect(lines(await update()) == ["175"])
        #expect(service.requested.isEmpty)
    }

    @Test func failureFallsBackToSavedDataAndRetriesSoon() async throws {
        try store.saveSelection(Sample.one)
        try store.saveSnapshot(Sample.snapshot([bus], fetchedAt: now - 600))
        service.automatic = .failure(TransitError.unreachable)
        let result = await update()
        #expect(lines(result) == ["175"])
        guard case let .moments(_, reload) = result else { return }
        #expect(reload == now + 900)
    }

    @Test func failureWithNothingSavedHasNoDepartures() async throws {
        try store.saveSelection(Sample.one)
        service.automatic = .failure(TransitError.unreachable)
        #expect(await update() == .moments([WidgetMoment(date: now, next: [], updatedText: nil)], reload: now + 900))
    }

    @Test func stopChangedDuringRequestShowsTheNewStop() async throws {
        try store.saveSelection(Sample.one)
        async let result = update()
        await service.waitForRequests(1)
        try store.saveSelection(Sample.all)
        service.answer(Sample.one, with: .success([bus]))
        await service.waitForRequests(2)
        service.answer(Sample.all, with: .success([Sample.departure("22", at: now + 60)]))
        #expect(lines(await result) == ["22"])
        #expect(store.loadSnapshot()?.selection == Sample.all)
    }
}
