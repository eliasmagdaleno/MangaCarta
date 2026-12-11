import Foundation
import Testing
@testable import MangaCarta

/// A suspension controlled by the test, without blocking an executor thread.
actor ImportPagePause {
    private var continuations: [CheckedContinuation<Void, Never>] = []
    private(set) var reached = false
    private var released = false

    func pause() async {
        guard !released else { return }
        reached = true
        await withCheckedContinuation { continuations.append($0) }
    }

    func release() {
        released = true
        continuations.forEach { $0.resume() }
        continuations.removeAll()
    }
}

@Suite(.timeLimit(.minutes(1)))
struct LocalImportConcurrencyTests {
    private func fixture() throws -> (URL, URL) {
        let root = TestDirectory("LocalImportConcurrencyTests").url
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("book.cbz")
        try LocalTestZip.write([("001.png", LocalTestZip.png), ("002.png", LocalTestZip.png)], to: source)
        return (root, source)
    }

    private func waitForPause(_ pause: ImportPagePause) async throws {
        for _ in 0..<500 {
            if await pause.reached { return }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        Issue.record("Importer did not yield between pages")
    }

    @Test func readerGetsPagesWhileAnImportRuns() async throws {
        let (root, source) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let library = root.appendingPathComponent("library")
        let seed = LocalLibraryStore(root: library)
        guard case .imported(let record) = try await seed.importArchive(at: source) else { return }
        let next = root.appendingPathComponent("next.cbz")
        try LocalTestZip.write([("003.png", LocalTestZip.png)], to: next)
        let pause = ImportPagePause()
        let store = LocalLibraryStore(root: library, pageYield: { await pause.pause() })
        let task = Task { try await store.importArchive(at: next) }
        try await waitForPause(pause)
        let pages = await store.pageURLs(itemId: record.itemId, chapter: 1)
        #expect(pages.count == 2)
        #expect(await store.allRecords().count == 1)
        await pause.release()
        _ = try await task.value
    }

    @Test func twoImportsNeverOverlap() async throws {
        let (root, source) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let gate = LocalImportGate()
        let pause = ImportPagePause()
        let store = LocalLibraryStore(root: root.appendingPathComponent("library"), importGate: gate,
                                      pageYield: { await pause.pause() })
        let first = Task { try await store.importArchive(at: source) }
        try await waitForPause(pause)
        let second = Task { try await store.importArchive(at: source) }
        for _ in 0..<500 where await gate.waiterCount == 0 { await Task.yield() }
        #expect(await gate.waiterCount == 1)
        let staged = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("library/.staging").path)
        #expect(staged.count == 1)
        await pause.release()
        _ = try await first.value
        let result = try await second.value
        let records = await store.allRecords()
        #expect(result == .duplicate(itemId: try #require(records.first).itemId))
        #expect(await gate.isBusy == false)
    }

    @Test func waitingImportCanBeCancelled() async throws {
        let (root, source) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let gate = LocalImportGate()
        try await gate.acquire()
        let store = LocalLibraryStore(root: root.appendingPathComponent("library"), importGate: gate)
        let waiting = Task { try await store.importArchive(at: source) }
        for _ in 0..<500 where await gate.waiterCount == 0 { await Task.yield() }
        #expect(await gate.waiterCount == 1)
        waiting.cancel()
        do { _ = try await waiting.value; Issue.record("Cancelled waiter succeeded") }
        catch { #expect(error as? LocalImportError == .cancelled) }
        #expect(await gate.waiterCount == 0)
        #expect(await gate.isBusy)
        await gate.release()
        _ = try await store.importArchive(at: source)
        #expect(await gate.isBusy == false)
    }

    @Test func sameFileTwiceYieldsOneItem() async throws {
        let (root, source) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let pause = ImportPagePause()
        let library = root.appendingPathComponent("library")
        let store = LocalLibraryStore(root: library, pageYield: { await pause.pause() })
        // A different writer can publish a record while this store is suspended.
        let writer = LocalLibraryStore(root: root.appendingPathComponent("writer"))
        guard case .imported(let existing) = try await writer.importArchive(at: source) else { return }
        let task = Task { try await store.importArchive(at: source) }
        try await waitForPause(pause)
        try FileManager.default.copyItem(at: root.appendingPathComponent("writer").appendingPathComponent(existing.itemId),
                                         to: library.appendingPathComponent(existing.itemId))
        await pause.release()
        #expect(try await task.value == .duplicate(itemId: existing.itemId))
        #expect(await store.allRecords().count == 1)
        #expect(try FileManager.default.contentsOfDirectory(atPath: library.appendingPathComponent(".staging").path).isEmpty)
    }

    @Test func cancellationAfterPageReleasesGateAndCleansStaging() async throws {
        let (root, source) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let gate = LocalImportGate()
        let pause = ImportPagePause()
        let store = LocalLibraryStore(root: root.appendingPathComponent("library"), importGate: gate,
                                      pageYield: { await pause.pause() })
        let task = Task { try await store.importArchive(at: source) }
        try await waitForPause(pause)
        task.cancel()
        await pause.release()
        do { _ = try await task.value; Issue.record("Cancelled import succeeded") }
        catch { #expect(error as? LocalImportError == .cancelled) }
        #expect(await gate.isBusy == false)
        #expect(await store.allRecords().isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("library/.staging").path).isEmpty)
    }

    @Test func gateResumesWaitersInArrivalOrder() async throws {
        let gate = LocalImportGate()
        try await gate.acquire()
        let first = Task { try await gate.acquire() }
        for _ in 0..<500 where await gate.waiterCount < 1 { await Task.yield() }
        try #require(await gate.waiterCount == 1)
        let second = Task { try await gate.acquire() }
        for _ in 0..<500 where await gate.waiterCount < 2 { await Task.yield() }
        try #require(await gate.waiterCount == 2)
        await gate.release()
        try await first.value
        #expect(await gate.waiterCount == 1)
        #expect(await gate.isBusy)
        await gate.release()
        try await second.value
        await gate.release()
        #expect(await gate.isBusy == false)
    }

    @Test func failedImportReleasesTheGate() async throws {
        let (root, source) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let gate = LocalImportGate()
        let store = LocalLibraryStore(root: root.appendingPathComponent("library"), importGate: gate)
        do { _ = try await store.importArchive(at: root.appendingPathComponent("missing.cbz")); Issue.record("Expected failure") }
        catch { }
        try #require(await gate.isBusy == false)
        _ = try await store.importArchive(at: source)
        #expect(await gate.isBusy == false)
    }
}
