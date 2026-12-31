import Combine
import Foundation
import Testing
@testable import Etoki

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct LocalFolderRecoveryTests {
    @Test func failedChoosePreservesOldMemoryAndStatus() async throws {
        let f = try RecoveryFolderFixture()
        defer { f.remove() }
        try f.write("old.cbz")
        await f.coordinator.choose(f.folder)
        await f.coordinator.confirmImports()
        f.imported = [] // The reader deleted this copy; the folder must remember that.
        let before = f.store.folders
        let status = f.coordinator.status
        f.io.unavailable = true
        await f.coordinator.choose(f.folder)
        #expect(f.store.folders == before)
        #expect(f.coordinator.status == status)
        #expect(f.coordinator.errorMessage == "Etoki can't open that folder.")
    }

    @Test func failedChoiceWithNoFolderStaysNone() async throws {
        let f = try RecoveryFolderFixture()
        defer { f.remove() }
        f.io.deny = true
        await f.coordinator.choose(f.folder)
        #expect(f.store.folders.isEmpty)
        #expect(f.coordinator.status == .none)
        #expect(f.coordinator.errorMessage == "Etoki can't open that folder.")
    }

    @Test func lateAccessErrorAfterStopStaysNone() async throws {
        let f = try RecoveryFolderFixture()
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
        #expect(f.coordinator.errorMessage == nil)
    }

    @Test func confirmationCountsOnlyPendingAutomaticCopies() async throws {
        let f = try RecoveryFolderFixture()
        defer { f.remove() }
        for name in ["a.cbz", "b.cbz", "cloud.cbz"] { try f.write(name) }
        let files = f.io.scan(f.folder).files
        try f.store.save([LocalFolderRecord(id: UUID(), bookmark: Data(), displayName: "Comics", importsConfirmed: false,
            entries: files.filter { $0.path != "cloud.cbz" }.map {
                LocalFolderEntry(path: $0.path, size: $0.size, modifiedAt: $0.modifiedAt, itemId: $0.path)
            })])
        f.imported = ["a.cbz"] // b was deliberately deleted
        await f.coordinator.choose(f.folder)
        #expect(f.coordinator.status == .idle)
        #expect(f.store.folders.first?.lastScanAt != nil)
        #expect(f.store.folders.first?.importsConfirmed == false)
        try f.write("new.cbz")
        f.coordinator.scan(.foreground)
        await f.coordinator.waitUntilIdle()
        #expect(f.coordinator.status == .needsConfirmation(files: 1, bytes: 1))
    }

    @Test func readerConfirmationKeepsItsDownloadTrigger() async throws {
        let f = try RecoveryFolderFixture()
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
        let f = try RecoveryFolderFixture()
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
        f.coordinator.launch()
        f.coordinator.suspendForBackground()
        f.coordinator.returnToForeground()
        await f.coordinator.waitUntilIdle()
        #expect(f.imported == ["a.cbz"])
        #expect(f.coordinator.status == .needsConfirmation(files: 2, bytes: 2))
    }

    @Test func confirmWhileIdsAreSuspendedIsNotLost() async throws {
        let f = try RecoveryFolderFixture()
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
        let f = try RecoveryFolderFixture()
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
        let f = try RecoveryFolderFixture()
        defer { f.remove() }
        for name in ["a.cbz", "b.cbz", "c.cbz"] { try f.write(name) }
        await f.coordinator.choose(f.folder)
        f.removeRootAfterFirst = true
        await f.coordinator.confirmImports()
        #expect(f.imported == ["a.cbz"])
        #expect(f.coordinator.status == .needsFolder(.unavailable))
        #expect(f.coordinator.errorMessage == "Etoki can't open comics any more. Your imported comics are still here.")
        #expect(f.store.folders.first?.entries.count == 1)
        #expect(f.store.folders.first?.entries.allSatisfy { $0.failure == nil } == true)
        f.removeRootAfterFirst = false
        try FileManager.default.createDirectory(at: f.folder, withIntermediateDirectories: true)
        try f.write("b.cbz")
        try f.write("c.cbz")
        f.coordinator.scan(.foreground)
        await f.coordinator.waitUntilIdle()
        #expect(f.imported == ["a.cbz", "b.cbz", "c.cbz"])
    }

    @Test(arguments: [false, true]) func waitingDownloadCancelsWithoutFailure(background: Bool) async throws {
        let f = try RecoveryFolderFixture()
        defer { f.remove() }
        let download = RecoveryDownloadPause()
        f.download = download
        try f.write("cloud.cbz")
        await f.coordinator.choose(f.folder)
        // This explicitly requests the iCloud file; Copy must preserve that trigger.
        f.coordinator.scan(.reader)
        await f.coordinator.waitUntilIdle()
        let confirm = Task { await f.coordinator.confirmImports() }
        for _ in 0..<1000 {
            if await download.reached { break }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        #expect(await download.reached)
        if background {
            f.coordinator.launch()
            f.coordinator.suspendForBackground()
        } else {
            f.coordinator.cancelByReader()
        }
        await confirm.value
        #expect(await download.cancelled)
        #expect(f.imported.isEmpty)
        #expect(f.store.folders.first?.entries.isEmpty == true)
        #expect(f.store.folders.first?.importsConfirmed == background)
        #expect(f.coordinator.status == (background ? .idle : .needsConfirmation(files: 1, bytes: 1)))
    }

    @Test func rawCopyOutOfSpaceStopsWithoutBlamingFile() async throws {
        let f = try RecoveryFolderFixture()
        defer { f.remove() }
        try LocalTestZip.write([("001.png", LocalTestZip.png)], to: f.folder.appendingPathComponent("a.cbz"))
        let local = LocalLibraryStore(root: f.root.appendingPathComponent("library"),
            copyItem: { _, _ in throw CocoaError(.fileWriteOutOfSpace) })
        let coordinator = LocalFolderCoordinator(bookmarks: f.store, access: f.io,
            existingItemIds: { [] }, hasRoom: { _ in true }, importer: { file in
                _ = try await local.importArchive(at: file.url)
                return "unexpected"
            })
        await coordinator.choose(f.folder)
        await coordinator.confirmImports()
        #expect(coordinator.errorMessage == "Not enough storage available")
        #expect(f.store.folders.first?.entries.isEmpty == true)
        #expect(await local.allRecords().isEmpty)
        let staging = f.root.appendingPathComponent("library/.staging")
        #expect(try FileManager.default.contentsOfDirectory(atPath: staging.path).isEmpty)
    }

    @Test func productionWaitUsesManualImportViewModel() async throws {
        let f = try RecoveryFolderFixture()
        defer { f.remove() }
        let defaults = TestDefaults("FolderManualWait")
        defer { defaults.remove() }
        let manualFile = f.root.appendingPathComponent("manual.cbz")
        try LocalTestZip.write([("001.png", LocalTestZip.png), ("002.png", LocalTestZip.png)], to: manualFile)
        try LocalTestZip.write([("003.png", LocalTestZip.png)], to: f.folder.appendingPathComponent("folder.cbz"))
        let pause = ImportPagePause()
        let gate = LocalImportGate()
        let local = LocalLibraryStore(root: f.root.appendingPathComponent("library"), importGate: gate,
            pageYield: { await pause.pause() })
        let works = WorkStore(directory: f.root.appendingPathComponent("works"))
        let registry = SourceRegistry(sources: [LocalSource(store: local)], defaults: defaults.defaults)
        let library = LibraryStore(defaults: defaults.defaults, works: works, registry: registry)
        let manual = LocalImportViewModel(announce: { _ in })
        manual.configure(registry: registry, library: library, works: works,
            readingModes: ReadingModeStore(defaults: defaults.defaults, works: works))
        let coordinator = LocalFolderCoordinator(bookmarks: f.store, access: f.io, local: local,
            registrar: LocalImportRegistrar(library: library, works: works, readingModes: nil),
            manualImportIsRunning: { manual.isImporting }, deletion: { _ in })
        await coordinator.choose(f.folder)
        manual.importFiles([manualFile])
        await f.wait(pause)
        #expect(manual.isImporting)
        let confirm = Task { await coordinator.confirmImports() }
        try await Task.sleep(nanoseconds: 150_000_000)
        #expect(await gate.waiterCount == 0)
        #expect(coordinator.status == .needsConfirmation(files: 1,
            bytes: Int64(try Data(contentsOf: f.folder.appendingPathComponent("folder.cbz")).count)))
        await pause.release()
        await confirm.value
        #expect(await local.allRecords().count == 2)
    }

    @Test func readerCancelDuringRealCopyRollsBackOnlyCurrentFile() async throws {
        let f = try RecoveryFolderFixture()
        defer { f.remove() }
        for (index, name) in ["a.cbz", "b.cbz", "c.cbz"].enumerated() {
            try LocalTestZip.write([("00\(index).png", LocalTestZip.png)], to: f.folder.appendingPathComponent(name))
        }
        let pause = ImportPagePause()
        let counter = RecoveryPageCounter(pause: pause)
        let local = LocalLibraryStore(root: f.root.appendingPathComponent("library"),
            pageYield: { await counter.yield() })
        let coordinator = LocalFolderCoordinator(bookmarks: f.store, access: f.io,
            existingItemIds: { Set(await local.allRecords().map(\.itemId)) }, hasRoom: { _ in true },
            importer: { file in
                switch try await local.importArchive(at: file.url) {
                case .imported(let record): return record.itemId
                case .duplicate(let id): return id
                }
            })
        await coordinator.choose(f.folder)
        let confirm = Task { await coordinator.confirmImports() }
        await f.wait(pause)
        coordinator.cancelByReader()
        await pause.release()
        await confirm.value
        #expect(await local.allRecords().count == 1)
        #expect(f.store.folders.first?.entries.map(\.path) == ["a.cbz"])
        #expect(coordinator.status == .needsConfirmation(files: 2,
            bytes: Int64(try Data(contentsOf: f.folder.appendingPathComponent("b.cbz")).count * 2)))
        #expect(try FileManager.default.contentsOfDirectory(atPath: f.root.appendingPathComponent("library/.staging").path).isEmpty)
        coordinator.launch()
        coordinator.suspendForBackground()
        coordinator.returnToForeground()
        await coordinator.waitUntilIdle()
        #expect(await local.allRecords().count == 1)
    }

    @Test func waitingDownloadLeavesLocalPagesAvailable() async throws {
        let f = try RecoveryFolderFixture()
        defer { f.remove() }
        let source = f.root.appendingPathComponent("seed.cbz")
        try LocalTestZip.write([("001.png", LocalTestZip.png)], to: source)
        let local = LocalLibraryStore(root: f.root.appendingPathComponent("library"))
        guard case .imported(let seed) = try await local.importArchive(at: source) else {
            Issue.record("Could not import seed"); return
        }
        try f.write("cloud.cbz")
        let pause = RecoveryDownloadPause()
        let coordinator = LocalFolderCoordinator(bookmarks: f.store, access: f.io, scanner: { [io = f.io] in io.scan($0) },
            existingItemIds: { Set(await local.allRecords().map(\.itemId)) }, hasRoom: { _ in true },
            downloadWaitingFile: { _ in try await pause.wait() }, importer: { file in
                _ = try await local.importArchive(at: file.url)
                return "unexpected"
            })
        await coordinator.choose(f.folder)
        coordinator.scan(.reader)
        await coordinator.waitUntilIdle()
        let confirm = Task { await coordinator.confirmImports() }
        for _ in 0..<1000 {
            if await pause.reached { break }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        #expect(await pause.reached)
        #expect(await local.pageURLs(itemId: seed.itemId, chapter: 1).count == 1)
        coordinator.cancelByReader()
        await confirm.value
        #expect(await pause.cancelled)
        #expect(await local.allRecords().count == 1)
    }

    @Test(arguments: [false, true]) func singleFileRetryPreservesTheFolderQuestion(cancel: Bool) async throws {
        let f = try RecoveryFolderFixture()
        defer { f.remove() }
        for name in ["a.cbz", "b.cbz", "c.cbz", "cloud.cbz"] { try f.write(name) }
        let deleted = try #require(f.io.scan(f.folder).files.first { $0.path == "b.cbz" })
        try f.store.save([LocalFolderRecord(id: UUID(), bookmark: Data(), displayName: "Comics", importsConfirmed: false,
            entries: [.init(path: deleted.path, size: deleted.size, modifiedAt: deleted.modifiedAt, itemId: "deleted")])])
        f.coordinator.scan(.launch)
        await f.coordinator.waitUntilIdle()
        let pause = ImportPagePause()
        if cancel { f.copyPause = pause }
        let retry = Task { await f.coordinator.importAgain(path: "b.cbz") }
        if cancel {
            await f.wait(pause)
            f.coordinator.cancelByReader()
            await pause.release()
        }
        await retry.value
        #expect(f.coordinator.status == .needsConfirmation(files: 2, bytes: 2))
        #expect(f.imported == (cancel ? [] : ["b.cbz"]))
        await f.coordinator.confirmImports()
        #expect(f.imported == (cancel ? ["a.cbz", "c.cbz"] : ["b.cbz", "a.cbz", "c.cbz"]))
        #expect(!f.imported.contains("cloud.cbz"))
    }

    @Test func singleFileStorageFailureKeepsTheFolderQuestion() async throws {
        let f = try RecoveryFolderFixture()
        defer { f.remove() }
        for name in ["a.cbz", "b.cbz", "c.cbz"] { try f.write(name) }
        let deleted = try #require(f.io.scan(f.folder).files.first { $0.path == "b.cbz" })
        try f.store.save([LocalFolderRecord(id: UUID(), bookmark: Data(), displayName: "Comics", importsConfirmed: false,
            entries: [.init(path: deleted.path, size: deleted.size, modifiedAt: deleted.modifiedAt, itemId: "deleted")])])
        f.room = false
        await f.coordinator.importAgain(path: "b.cbz")
        #expect(f.coordinator.status == .needsConfirmation(files: 2, bytes: 2))
        #expect(f.coordinator.errorMessage == "Not enough storage available")
    }

    @Test func fileRowsWaitForLoadingAndReflectExistingCopies() {
        var entry = LocalFolderEntry(path: "a.cbz", size: 1, modifiedAt: 1, itemId: "current", olderItemIds: ["older"])
        #expect(!LocalFolderFilePresentation.isVisible(entry, loaded: false, existingIds: []))
        #expect(!LocalFolderFilePresentation.isVisible(entry, loaded: true, existingIds: ["current"]))
        #expect(!LocalFolderFilePresentation.hasOlderCopy(entry, existingIds: ["current"]))
        #expect(LocalFolderFilePresentation.isVisible(entry, loaded: true, existingIds: ["current", "older"]))
        entry.isMissing = true
        #expect(!LocalFolderFilePresentation.canImport(entry))
    }

    @Test func failedChoiceErrorIsVisibleBesideLostFolderSentence() {
        let lost = "Etoki can't open Comics any more. Your imported comics are still here."
        #expect(LocalFolderFilePresentation.errors(coordinator: "Etoki can't open that folder.", displayedSentence: lost)
            == ["Etoki can't open that folder."])
        #expect(LocalFolderFilePresentation.errors(coordinator: lost, displayedSentence: lost).isEmpty)
    }

    @Test func retryErrorIsVisibleAtTheFilesScreen() {
        #expect(LocalFolderFilePresentation.errors(coordinator: "Not enough storage available") == ["Not enough storage available"])
        #expect(LocalFolderFilePresentation.errors(local: "Delete failed", coordinator: "Folder unavailable")
            == ["Delete failed", "Folder unavailable"])
    }

    @Test func missingRowsDisappearOnlyWhenEveryCopyIsDeleted() {
        let entry = LocalFolderEntry(path: "a.cbz", size: 1, modifiedAt: 1,
            itemId: "current", olderItemIds: ["older"], isMissing: true)
        #expect(!LocalFolderFilePresentation.isVisible(entry, loaded: true, existingIds: []))
        #expect(LocalFolderFilePresentation.isVisible(entry, loaded: true, existingIds: ["older"]))
        #expect(LocalFolderFilePresentation.isVisible(entry, loaded: true, existingIds: ["current"]))
    }

    @Test func aFreshScanReadsJustNow() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        #expect(LocalFolderFilePresentation.checkedText(now, now: now) == "just now")
        #expect(LocalFolderFilePresentation.checkedText(now.addingTimeInterval(-59), now: now) == "just now")
        #expect(LocalFolderFilePresentation.checkedText(now.addingTimeInterval(-120), now: now) != "just now")
    }

    @Test func idleSummaryOmitsZeroCounts() {
        #expect(LocalFolderFilePresentation.idleSentence(name: "Comics", checked: "5 minutes ago", new: 0, missing: 0, failed: 0)
            == "Comics · Checked 5 minutes ago")
        #expect(LocalFolderFilePresentation.idleSentence(name: "Comics", checked: "5 minutes ago", new: 3, missing: 0, failed: 0)
            == "Comics · Checked 5 minutes ago · 3 new")
        #expect(LocalFolderFilePresentation.idleSentence(name: "Comics", checked: "5 minutes ago", new: 3, missing: 1, failed: 2)
            == "Comics · Checked 5 minutes ago · 3 new, 1 missing, 2 couldn't be read")
    }

    @Test func unchangedScanPublishesOnlyLastScanWrite() async throws {
        let f = try RecoveryFolderFixture()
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
private final class RecoveryFolderFixture {
    let root = TestDirectory("LocalFolderRecoveryTests").url
    let folder: URL
    let store: LocalFolderBookmarkStore
    let io: RecoveryFolderIO
    var imported: [String] = []
    var room = true
    var idsPause: ImportPagePause?
    var copyPause: ImportPagePause?
    var removeRootAfterFirst = false
    var download: RecoveryDownloadPause?
    lazy var coordinator = LocalFolderCoordinator(bookmarks: store, access: io, scanner: { [io] in io.scan($0) },
        existingItemIds: {
            if let pause = self.idsPause { await pause.pause() }
            return Set(self.imported)
        }, hasRoom: { _ in self.room }, downloadWaitingFile: { [weak self] _ in
            if let download = await self?.download { try await download.wait() }
        }, importer: { file in
            if file.path == "b.cbz", let pause = self.copyPause { await pause.pause() }
            try Task.checkCancellation()
            self.imported.append(file.path)
            if self.removeRootAfterFirst { try FileManager.default.removeItem(at: self.folder) }
            return file.path
        })
    init() throws {
        folder = root.appendingPathComponent("comics")
        store = LocalFolderBookmarkStore(directory: root.appendingPathComponent("state"))
        io = RecoveryFolderIO(folder)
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

private final class RecoveryFolderIO: LocalFolderAccessing, @unchecked Sendable {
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

private actor RecoveryDownloadPause {
    private var continuation: CheckedContinuation<Void, Error>?
    private(set) var reached = false
    private(set) var cancelled = false
    func wait() async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                reached = true
                if cancelled {
                    continuation.resume(throwing: CancellationError())
                } else {
                    self.continuation = continuation
                }
            }
        } onCancel: {
            Task { await self.cancel() }
        }
    }
    private func cancel() {
        cancelled = true
        continuation?.resume(throwing: CancellationError())
        continuation = nil
    }
}

private actor RecoveryPageCounter {
    private var count = 0
    let pause: ImportPagePause
    init(pause: ImportPagePause) { self.pause = pause }
    func yield() async {
        count += 1
        if count == 2 { await pause.pause() }
    }
}
