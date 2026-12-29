import Foundation
import Testing
@testable import DeparturesCore

func temporaryDirectory() throws -> URL {
    let url = URL.temporaryDirectory.appending(path: "DeparturesCoreTests-\(UUID())")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@Suite struct SharedStoreTests {
    let directory: URL
    let store: SharedStore
    let snapshot = Sample.snapshot(
        [Sample.departure(at: warsaw("2026-12-29 22:57:00"))], fetchedAt: warsaw("2026-12-29 22:54:00"))

    init() throws {
        directory = try temporaryDirectory()
        store = SharedStore(directory: directory)
    }

    @Test func valuesSurviveRestart() throws {
        try store.saveSelection(Sample.one)
        try store.saveSnapshot(snapshot)
        let reopened = SharedStore(directory: directory)
        #expect(reopened.loadSelection() == Sample.one)
        #expect(reopened.loadSnapshot() == snapshot)
    }

    @Test func startsEmpty() {
        #expect(store.loadSelection() == nil)
        #expect(store.loadSnapshot() == nil)
    }

    @Test func savingSelectionRemovesSnapshot() throws {
        try store.saveSelection(Sample.one)
        try store.saveSnapshot(snapshot)
        try store.saveSelection(Sample.one)
        #expect(store.loadSnapshot() == nil)
    }

    @Test func mismatchedSnapshotIsNotSaved() throws {
        try store.saveSelection(Sample.all)
        try store.saveSnapshot(snapshot)
        try store.saveSelection(Sample.one)
        #expect(store.loadSnapshot() == nil)
    }

    @Test func corruptFilesLoadAsNil() throws {
        try store.saveSelection(Sample.one)
        try store.saveSnapshot(snapshot)
        for file in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            try Data("broken".utf8).write(to: file)
        }
        #expect(store.loadSelection() == nil)
        #expect(store.loadSnapshot() == nil)
    }
}
