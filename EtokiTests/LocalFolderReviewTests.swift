import Combine
import Foundation
import Testing
@testable import Etoki

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct LocalFolderReviewTests {
    @Test func failedChoosePreservesOldMemoryAndStatus() async throws {
        let f = try ReviewFolderFixture()
        defer { f.remove() }
        try f.write("old.cbz")
        await f.coordinator.choose(f.folder)
        let before = f.store.folders
        let status = f.coordinator.status
        f.io.unavailable = true
        await f.coordinator.choose(f.folder)
        #expect(f.store.folders == before)
        #expect(f.coordinator.status == status)
        #expect(f.coordinator.errorMessage != nil)
    }

    @Test func failedChoiceWithNoFolderStaysNone() async throws {
        let f = try ReviewFolderFixture()
        defer { f.remove() }
        f.io.deny = true
        await f.coordinator.choose(f.folder)
        #expect(f.store.folders.isEmpty)
        #expect(f.coordinator.status == .none)
        #expect(f.coordinator.errorMessage != nil)
    }

    @Test func lateAccessErrorAfterStopStaysNone() async throws {
        let f = try ReviewFolderFixture()
        defer { f.remove() }
        try f.write("a.cbz")
        await f.coordinator.choose(f.folder)
        f.io.deny = true
        f.io.hold = true
        f.coordinator.scan(.reader)
        for _ in 0..<1000 {
            if f.io.reached { break }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        #expect(f.io.reached)
        f.coordinator.stopWatching()
        f.io.release()
        await f.coordinator.waitUntilIdle()
        #expect(f.coordinator.status == .none)
    }

    @Test func confirmationCountsOnlyPendingAutomaticCopies() async throws {
        let f = try ReviewFolderFixture()
        defer { f.remove() }
        for name in ["a.cbz", "b.cbz", "cloud.cbz"] { try f.write(name) }
        let files = f.io.scan(f.folder).files
        try f.store.save([LocalFolderRecord(id: UUID(), bookmark: Data(), displayName: "Comics", importsConfirmed: false,
            entries: files.filter { $0.path != "cloud.cbz" }.map {
                LocalFolderEntry(path: $0.path, size: $0.size, modifiedAt: $0.modifiedAt, itemId: $0.path)
            })])
        f.imported = ["a.cbz"] // b was deliberately deleted
        f.coordinator.scan(.launch)
        await f.coordinator.waitUntilIdle()
        #expect(f.coordinator.status == .idle)
        #expect(f.store.folders.first?.lastScanAt != nil)
        #expect(f.store.folders.first?.importsConfirmed == false)
        try f.write("new.cbz")
        f.coordinator.scan(.foreground)
        await f.coordinator.waitUntilIdle()
        #expect(f.coordinator.status == .needsConfirmation(files: 1, bytes: 1))
    }

    @Test func readerConfirmationKeepsItsDownloadTrigger() async throws {
        let f = try ReviewFolderFixture()
        defer { f.remove() }
        try f.write("cloud.cbz")
        await f.coordinator.choose(f.folder)
        f.coordinator.scan(.reader)
        await f.coordinator.waitUntilIdle()
        #expect(f.coordinator.status == .needsConfirmation(files: 1, bytes: 1))
        await f.coordinator.confirmImports()
        #expect(f.imported == ["cloud.cbz"])
    }

    @Test func cancelMidCopyKeepsCompletedFilesAndRemainingCount() async throws {
        let f = try ReviewFolderFixture()
        defer { f.remove() }
        for name in ["a.cbz", "b.cbz", "c.cbz"] { try f.write(name) }
        await f.coordinator.choose(f.folder)
        let pause = ImportPagePause()
        f.copyPause = pause
        let confirm = Task { await f.coordinator.confirmImports() }
        await f.wait(pause)
        f.coordinator.cancelByReader()
        await pause.release()
        await confirm.value
        #expect(f.imported == ["a.cbz"])
        #expect(f.coordinator.status == .needsConfirmation(files: 2, bytes: 2))
        #expect(f.store.folders.first?.entries.map(\.path) == ["a.cbz"])
        f.coordinator.suspendForBackground()
        f.coordinator.returnToForeground()
        await f.coordinator.waitUntilIdle()
        #expect(f.imported == ["a.cbz"])
        #expect(f.coordinator.status == .needsConfirmation(files: 2, bytes: 2))
    }

    @Test func confirmWhileIdsAreSuspendedIsNotLost() async throws {
        let f = try ReviewFolderFixture()
        defer { f.remove() }
        try f.write("a.cbz")
        await f.coordinator.choose(f.folder)
        let pause = ImportPagePause()
        f.idsPause = pause
        f.coordinator.scan(.reader)
        await f.wait(pause)
        let confirm = Task { await f.coordinator.confirmImports() }
        for _ in 0..<100 { await Task.yield() }
        await pause.release()
        await confirm.value
        #expect(f.imported == ["a.cbz"])
        #expect(f.coordinator.status == .idle)
    }

    @Test func confirmWhileCancelledCopyUnwindsResumesCopying() async throws {
        let f = try ReviewFolderFixture()
        defer { f.remove() }
        try f.write("a.cbz")
        try f.write("b.cbz")
        await f.coordinator.choose(f.folder)
        let pause = ImportPagePause()
        f.copyPause = pause
        let first = Task { await f.coordinator.confirmImports() }
        await f.wait(pause)
        f.coordinator.cancelByReader()
        let confirm = Task { await f.coordinator.confirmImports() }
        for _ in 0..<100 { await Task.yield() }
        await pause.release()
        await first.value
        await confirm.value
        #expect(f.imported == ["a.cbz", "b.cbz"])
    }

    @Test func rootLostAfterFirstCopyStopsWithoutFileFailures() async throws {
        let f = try ReviewFolderFixture()
        defer { f.remove() }
        for name in ["a.cbz", "b.cbz", "c.cbz"] { try f.write(name) }
        await f.coordinator.choose(f.folder)
        f.removeRootAfterFirst = true
        await f.coordinator.confirmImports()
        #expect(f.imported == ["a.cbz"])
        #expect(f.coordinator.status == .needsFolder(.unavailable))
        #expect(f.store.folders.first?.entries.count == 1)
        #expect(f.store.folders.first?.entries.allSatisfy { $0.failure == nil } == true)
    }

    @Test func unchangedScanPublishesOnlyLastScanWrite() async throws {
        let f = try ReviewFolderFixture()
        defer { f.remove() }
        try f.write("a.cbz")
        await f.coordinator.choose(f.folder)
        await f.coordinator.confirmImports()
        var writes = 0
        let token = f.store.$folders.dropFirst().sink { _ in writes += 1 }
        f.coordinator.scan(.foreground)
        await f.coordinator.waitUntilIdle()
        #expect(writes == 1)
        withExtendedLifetime(token) {}
    }
}

@MainActor
private final class ReviewFolderFixture {
    let root = TestDirectory("LocalFolderReviewTests").url
    let folder: URL
    let store: LocalFolderBookmarkStore
    let io: ReviewFolderIO
    var imported: [String] = []
    var idsPause: ImportPagePause?
    var copyPause: ImportPagePause?
    var removeRootAfterFirst = false
    lazy var coordinator = LocalFolderCoordinator(bookmarks: store, access: io, scanner: { [io] in io.scan($0) },
        existingItemIds: {
            if let pause = self.idsPause { await pause.pause() }
            return Set(self.imported)
        }, hasRoom: { _ in true }, importer: { file in
            if file.path == "b.cbz", let pause = self.copyPause { await pause.pause() }
            try Task.checkCancellation()
            self.imported.append(file.path)
            if self.removeRootAfterFirst { try FileManager.default.removeItem(at: self.folder) }
            return file.path
        })
    init() throws {
        folder = root.appendingPathComponent("comics")
        store = LocalFolderBookmarkStore(directory: root.appendingPathComponent("state"))
        io = ReviewFolderIO(folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    func write(_ name: String) throws { try Data([1]).write(to: folder.appendingPathComponent(name)) }
    func remove() { try? FileManager.default.removeItem(at: root) }
    func wait(_ pause: ImportPagePause) async {
        for _ in 0..<1000 {
            if await pause.reached { return }
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        Issue.record("Operation did not reach suspension")
    }
}

private final class ReviewFolderIO: LocalFolderAccessing, @unchecked Sendable {
    let url: URL
    private let lock = NSLock()
    private let gate = DispatchSemaphore(value: 0)
    private var unavailableValue = false
    private var denyValue = false
    private var holdValue = false
    private var reachedValue = false
    var unavailable: Bool { get { lock.withLock { unavailableValue } } set { lock.withLock { unavailableValue = newValue } } }
    var deny: Bool { get { lock.withLock { denyValue } } set { lock.withLock { denyValue = newValue } } }
    var hold: Bool { get { lock.withLock { holdValue } } set { lock.withLock { holdValue = newValue } } }
    var reached: Bool { lock.withLock { reachedValue } }
    init(_ url: URL) { self.url = url }
    func release() { gate.signal() }
    func makeBookmark(for url: URL) throws -> Data {
        if deny { throw LocalFolderAccessError.permissionLost }
        return Data()
    }
    func open(_ bookmark: Data) throws -> LocalFolderLease {
        if hold { lock.withLock { reachedValue = true }; gate.wait() }
        if deny { throw LocalFolderAccessError.permissionLost }
        return LocalFolderLease(url: url, refreshedBookmark: nil, stop: {})
    }
    func scan(_ root: URL) -> LocalFolderScanResult {
        if unavailable { return .init(files: [], isComplete: false) }
        return LocalFolderScanner(metadata: { url in
            var metadata = try LocalFolderScanner.resourceValues(url)
            metadata.isWaiting = url.lastPathComponent == "cloud.cbz"
            return metadata
        }).scan(root)
    }
}
