import Foundation
import Testing
@testable import Etoki

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct LocalFolderCoordinatorTests {
    @Test func firstScanCopiesNothingUntilConfirmed() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        try fixture.write("a.cbz")
        await fixture.coordinator.choose(fixture.folder)
        #expect(fixture.coordinator.status == .needsConfirmation(files: 1, bytes: 1))
        #expect(fixture.imported.isEmpty)
        await fixture.coordinator.confirmImports()
        #expect(fixture.imported == ["a.cbz"])
        #expect(fixture.bookmarks.folders.first?.entries.first?.itemId == "a.cbz")
    }

    @Test func laterFilesCopyWithoutAsking() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        try fixture.write("a.cbz")
        await fixture.coordinator.choose(fixture.folder)
        await fixture.coordinator.confirmImports()
        try fixture.write("b.cbz")
        fixture.coordinator.scan(.foreground)
        await fixture.coordinator.waitUntilIdle()
        #expect(fixture.imported == ["a.cbz", "b.cbz"])
        #expect(fixture.coordinator.status == .idle)
    }

    @Test func readerCancelStopsAutomaticCopies() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        try fixture.write("a.cbz")
        await fixture.coordinator.choose(fixture.folder)
        await fixture.coordinator.confirmImports()
        fixture.coordinator.cancelByReader()
        try fixture.write("b.cbz")
        fixture.coordinator.scan(.foreground)
        await fixture.coordinator.waitUntilIdle()
        #expect(fixture.imported == ["a.cbz"])
        #expect(fixture.bookmarks.folders.first?.importsConfirmed == false)
    }

    @Test func fullDiskStopsWithoutBlamingAFile() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        fixture.room = false
        try fixture.write("a.cbz")
        await fixture.coordinator.choose(fixture.folder)
        await fixture.coordinator.confirmImports()
        #expect(fixture.imported.isEmpty)
        #expect(fixture.coordinator.errorMessage != nil)
        #expect(fixture.bookmarks.folders.first?.entries.isEmpty == true)
    }

    @Test func stopWatchingKeepsEveryCopy() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        try fixture.write("a.cbz")
        await fixture.coordinator.choose(fixture.folder)
        await fixture.coordinator.confirmImports()
        fixture.coordinator.stopWatching()
        #expect(fixture.bookmarks.folders.isEmpty)
        #expect(fixture.imported == ["a.cbz"])
        #expect(fixture.coordinator.status == .none)
    }
    @Test func automaticScanSkipsICloudAndScanNowDoesNot() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        try fixture.write("cloud.cbz")
        await fixture.coordinator.choose(fixture.folder)
        await fixture.coordinator.confirmImports()
        #expect(fixture.imported.isEmpty)
        #expect(fixture.coordinator.waitingCount == 1)
        fixture.coordinator.scan(.reader)
        await fixture.coordinator.waitUntilIdle()
        #expect(fixture.imported == ["cloud.cbz"])
    }

    @Test func launchAndReturnScanButABannerDoesNot() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        try fixture.write("a.cbz")
        await fixture.coordinator.choose(fixture.folder)
        await fixture.coordinator.confirmImports()
        fixture.coordinator.launch()
        await fixture.coordinator.waitUntilIdle()
        try fixture.write("b.cbz")
        fixture.coordinator.returnToForeground()
        await fixture.coordinator.waitUntilIdle()
        #expect(fixture.imported == ["a.cbz"])
        fixture.coordinator.launch()
        fixture.coordinator.suspendForBackground()
        fixture.coordinator.returnToForeground()
        await fixture.coordinator.waitUntilIdle()
        #expect(fixture.imported == ["a.cbz", "b.cbz"])
    }

    @Test func onlyOneScanRuns() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        try fixture.write("a.cbz")
        await fixture.coordinator.choose(fixture.folder)
        let pause = ImportPagePause()
        fixture.pause = pause
        let confirm = Task { await fixture.coordinator.confirmImports() }
        await wait(pause)
        fixture.coordinator.scan(.reader)
        fixture.coordinator.scan(.launch)
        await pause.release()
        await confirm.value
        #expect(fixture.imported == ["a.cbz"])
    }

    @Test func manualImportGoesFirst() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        try fixture.write("a.cbz")
        await fixture.coordinator.choose(fixture.folder)
        let pause = ImportPagePause()
        fixture.manualPause = pause
        let confirm = Task { await fixture.coordinator.confirmImports() }
        await wait(pause)
        #expect(fixture.imported.isEmpty)
        await pause.release()
        await confirm.value
        #expect(fixture.imported == ["a.cbz"])
    }

    @Test func leavingTheAppRollsBackOneFileAndResumes() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        try fixture.write("a.cbz")
        await fixture.coordinator.choose(fixture.folder)
        let pause = ImportPagePause()
        fixture.pause = pause
        let confirm = Task { await fixture.coordinator.confirmImports() }
        await wait(pause)
        fixture.coordinator.launch()
        fixture.coordinator.suspendForBackground()
        await pause.release()
        await confirm.value
        #expect(fixture.imported.isEmpty)
        #expect(fixture.bookmarks.folders.first?.importsConfirmed == true)
        fixture.pause = nil
        fixture.coordinator.returnToForeground()
        await fixture.coordinator.waitUntilIdle()
        #expect(fixture.imported == ["a.cbz"])
    }

    @Test func lostFolderKeepsEveryCopy() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        try fixture.write("a.cbz")
        await fixture.coordinator.choose(fixture.folder)
        await fixture.coordinator.confirmImports()
        try FileManager.default.removeItem(at: fixture.folder)
        fixture.coordinator.scan(.foreground)
        await fixture.coordinator.waitUntilIdle()
        #expect(fixture.coordinator.status == .needsFolder(.unavailable))
        #expect(fixture.bookmarks.folders.first?.entries.first?.itemId == "a.cbz")
        #expect(fixture.imported == ["a.cbz"])
    }

    @Test func fileSwappedForALinkIsRefused() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        try fixture.write("a.cbz")
        await fixture.coordinator.choose(fixture.folder)
        let pause = ImportPagePause()
        fixture.manualPause = pause
        let confirm = Task { await fixture.coordinator.confirmImports() }
        await wait(pause)
        let file = fixture.folder.appendingPathComponent("a.cbz")
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: fixture.root.appendingPathComponent("outside.cbz"))
        await pause.release()
        await confirm.value
        #expect(fixture.imported.isEmpty)
        #expect(fixture.bookmarks.folders.first?.entries.first?.failure != nil)
    }

    @Test func reconcilesNewChangedAndFailedEntries() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        let local = LocalLibraryStore(root: fixture.root.appendingPathComponent("library"))
        let coordinator = realCoordinator(fixture, local: local)
        let source = fixture.folder.appendingPathComponent("a.cbz")
        try LocalTestZip.write([("001.png", LocalTestZip.png)], to: source)
        try fixture.write("0bad.cbz")
        await coordinator.choose(fixture.folder)
        await coordinator.confirmImports()
        #expect(await local.allRecords().count == 1)
        #expect(fixture.bookmarks.folders.first?.entries.first { $0.path == "0bad.cbz" }?.failure != nil)
        let old = try #require(fixture.bookmarks.folders.first?.entries.first { $0.path == "a.cbz" }?.itemId)
        try LocalTestZip.write([("001.png", LocalTestZip.png), ("002.png", LocalTestZip.png)], to: source)
        coordinator.scan(.reader)
        await coordinator.waitUntilIdle()
        #expect(await local.allRecords().count == 2)
        #expect(fixture.bookmarks.folders.first?.entries.first { $0.path == "a.cbz" }?.olderItemIds == [old])
    }

    @Test func alreadyImportedFileIsLinkedNotDuplicated() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        let local = LocalLibraryStore(root: fixture.root.appendingPathComponent("library"))
        let source = fixture.folder.appendingPathComponent("a.cbz")
        try LocalTestZip.write([("001.png", LocalTestZip.png)], to: source)
        _ = try await local.importArchive(at: source)
        let coordinator = realCoordinator(fixture, local: local)
        await coordinator.choose(fixture.folder)
        await coordinator.confirmImports()
        #expect(await local.allRecords().count == 1)
        #expect(fixture.bookmarks.folders.first?.entries.first?.itemId == (await local.allRecords().first?.itemId))
    }

    @Test func relaunchAfterEachFileLosesNothing() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        try fixture.write("a.cbz")
        try fixture.write("b.cbz")
        await fixture.coordinator.choose(fixture.folder)
        let pause = ImportPagePause()
        fixture.pause = pause
        fixture.pausePath = "b.cbz"
        let confirm = Task { await fixture.coordinator.confirmImports() }
        await wait(pause)
        let reloaded = LocalFolderBookmarkStore(directory: fixture.root.appendingPathComponent("state"))
        #expect(reloaded.folders.first?.entries.map(\.itemId) == ["a.cbz"])
        #expect(reloaded.folders.first?.importsConfirmed == true)
        fixture.coordinator.launch()
        fixture.coordinator.suspendForBackground()
        await pause.release()
        await confirm.value
        let relaunched = LocalFolderCoordinator(bookmarks: reloaded, access: FolderCoordinatorAccess(url: fixture.folder),
            existingItemIds: { Set(fixture.imported) }, hasRoom: { _ in true }, importer: { file in
                fixture.imported.append(file.path)
                return file.path
            })
        relaunched.launch()
        await relaunched.waitUntilIdle()
        #expect(fixture.imported == ["a.cbz", "b.cbz"])
        #expect(reloaded.folders.first?.entries.count == 2)
    }

    @Test func spaceRequiresTwiceTheSourcePlusReserve() async throws {
        let root = TestDirectory("LocalFolderCapacityTests").url
        defer { try? FileManager.default.removeItem(at: root) }
        let exact = LocalLibraryStore(root: root, availableCapacity: { _ in localImportStagingReserve + 20 })
        #expect(await exact.hasRoom(for: 10))
        #expect(await exact.hasRoom(for: 11) == false)
        #expect(await exact.hasRoom(for: -1) == false)
        #expect(await exact.hasRoom(for: Int64.max) == false)
        let unknown = LocalLibraryStore(root: root, availableCapacity: { _ in throw CocoaError(.fileReadUnknown) })
        #expect(await unknown.hasRoom(for: 1) == false)
    }

    @Test func scanLeavesHistoryReadMarksAndPositionsUntouched() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        let defaults = TestDefaults("LocalFolderHistoryTests")
        defer { defaults.remove() }
        let works = WorkStore(directory: fixture.root.appendingPathComponent("works"))
        let history = HistoryStore(defaults: defaults.defaults, works: works)
        let manga = Manga(id: "existing", sourceId: "local", title: "Existing", description: "",
            status: "completed", year: nil, coverURL: nil, malId: nil)
        let chapter = Chapter(id: "existing/1", number: "1", title: nil)
        history.record(manga: manga, chapter: chapter, position: ReadingPosition(page: 2, fraction: 0.4), pageCount: 10)
        history.markRead(manga: manga, chapter: Chapter(id: "existing/2", number: "2", title: nil))
        let before = history.entries
        let local = LocalLibraryStore(root: fixture.root.appendingPathComponent("library"))
        let library = LibraryStore(defaults: defaults.defaults, works: works)
        let registrar = LocalImportRegistrar(library: library, works: works, readingModes: nil)
        let coordinator = LocalFolderCoordinator(bookmarks: fixture.bookmarks,
            access: FolderCoordinatorAccess(url: fixture.folder), local: local, registrar: registrar,
            manualImportIsRunning: { false }, deletion: { _ in })
        try LocalTestZip.write([("001.png", LocalTestZip.png)], to: fixture.folder.appendingPathComponent("new.cbz"))
        await coordinator.choose(fixture.folder)
        await coordinator.confirmImports()
        #expect(history.entries == before)
        #expect(library.items.count == 1)
        history.flush()
        #expect(HistoryStore(defaults: defaults.defaults, works: works).entries == before)
    }

    @Test func scansRecordNoAnalytics() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        let defaults = TestDefaults("LocalFolderAnalyticsTests")
        defer { defaults.remove() }
        let works = WorkStore(directory: fixture.root.appendingPathComponent("works"))
        let consent = AnalyticsConsentStore(defaults: defaults.defaults)
        let recorder = AnalyticsRecorder(consent: consent,
            buffer: AnalyticsEventBuffer(directory: fixture.root.appendingPathComponent("analytics")),
            works: works, source: { _ in LocalSource() }, defaults: defaults.defaults)
        consent.accept()
        let before = recorder.events.count
        let library = LibraryStore(defaults: defaults.defaults, works: works)
        library.configureWorkSaved { recorder.workSaved(manga: $0, workID: $1) }
        let local = LocalLibraryStore(root: fixture.root.appendingPathComponent("library"))
        let registrar = LocalImportRegistrar(library: library, works: works, readingModes: nil)
        let coordinator = LocalFolderCoordinator(bookmarks: fixture.bookmarks,
            access: FolderCoordinatorAccess(url: fixture.folder), local: local, registrar: registrar,
            manualImportIsRunning: { false }, deletion: { _ in })
        try LocalTestZip.write([("001.png", LocalTestZip.png)], to: fixture.folder.appendingPathComponent("new.cbz"))
        await coordinator.choose(fixture.folder)
        await coordinator.confirmImports()
        coordinator.scan(.reader)
        await coordinator.waitUntilIdle()
        #expect(recorder.events.count == before)
        #expect(library.items.count == 1)
    }

    @Test func backgroundLaunchWaitsForFirstActive() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        try fixture.write("a.cbz")
        try fixture.bookmarks.save([LocalFolderRecord(id: UUID(), bookmark: Data(), displayName: "Comics", importsConfirmed: true)])
        var imports = 0
        let coordinator = LocalFolderCoordinator(bookmarks: fixture.bookmarks, initiallyInBackground: true,
            access: FolderCoordinatorAccess(url: fixture.folder), existingItemIds: { [] }, hasRoom: { _ in true },
            importer: { _ in imports += 1; return "copy" })
        coordinator.launch()
        await coordinator.waitUntilIdle()
        #expect(imports == 0)
        coordinator.returnToForeground()
        await coordinator.waitUntilIdle()
        #expect(imports == 1)
        coordinator.returnToForeground() // A banner or app-switcher return is not backgrounding.
        await coordinator.waitUntilIdle()
        #expect(imports == 1)
    }

    @Test func activationBeforeMigrationWaitsForLaunchHook() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        try fixture.write("a.cbz")
        try fixture.bookmarks.save([LocalFolderRecord(id: UUID(), bookmark: Data(), displayName: "Comics", importsConfirmed: true)])
        var imports = 0
        let coordinator = LocalFolderCoordinator(bookmarks: fixture.bookmarks, initiallyInBackground: true,
            access: FolderCoordinatorAccess(url: fixture.folder), existingItemIds: { [] }, hasRoom: { _ in true },
            importer: { _ in imports += 1; return "copy" })
        coordinator.returnToForeground()
        await coordinator.waitUntilIdle()
        #expect(imports == 0)
        coordinator.launch() // The app calls this only after LocalSeriesMigration.
        await coordinator.waitUntilIdle()
        #expect(imports == 1)
    }

    private func realCoordinator(_ fixture: FolderCoordinatorFixture, local: LocalLibraryStore) -> LocalFolderCoordinator {
        LocalFolderCoordinator(bookmarks: fixture.bookmarks, access: FolderCoordinatorAccess(url: fixture.folder),
            existingItemIds: { Set(await local.allRecords().map(\.itemId)) }, hasRoom: { _ in true }, importer: { file in
                switch try await local.importArchive(at: file.url) {
                case .imported(let record): return record.itemId
                case .duplicate(let id): return id
                }
            })
    }

    @Test func leaseStopsOnSuccessErrorAndCancellation() async throws {
        let fixture = try FolderCoordinatorFixture()
        defer { fixture.remove() }
        try fixture.write("a.cbz")
        await fixture.coordinator.choose(fixture.folder)
        await fixture.coordinator.confirmImports()
        #expect(fixture.accessCounts.values == [3, 3])
        fixture.room = false
        try fixture.write("b.cbz")
        fixture.coordinator.scan(.reader)
        await fixture.coordinator.waitUntilIdle()
        #expect(fixture.accessCounts.values == [4, 4])
        fixture.room = true
        let pause = ImportPagePause()
        fixture.pause = pause
        fixture.coordinator.scan(.reader)
        await wait(pause)
        fixture.coordinator.cancelByReader()
        await pause.release()
        await fixture.coordinator.waitUntilIdle()
        #expect(fixture.accessCounts.values == [5, 5])
    }

    private func wait(_ pause: ImportPagePause) async {
        for _ in 0..<1000 {
            if await pause.reached { return }
            await Task.yield()
        }
        Issue.record("Folder operation did not reach its test suspension")
    }

}

@MainActor
private final class FolderCoordinatorFixture {
    let root = TestDirectory("LocalFolderCoordinatorTests").url
    let bookmarks: LocalFolderBookmarkStore
    let folder: URL
    var imported: [String] = []
    let accessCounts = FolderAccessCounts()
    var room = true
    var pausePath: String?
    var pause: ImportPagePause?
    var manualPause: ImportPagePause?
    lazy var coordinator = LocalFolderCoordinator(bookmarks: bookmarks, access: FolderCoordinatorAccess(url: folder, counts: accessCounts),
        scanner: { root in
            let scan = LocalFolderScanner(metadata: { url in
                var values = try LocalFolderScanner.resourceValues(url)
                values.isWaiting = url.lastPathComponent == "cloud.cbz"
                return values
            }).scan(root)
            return scan
        }, existingItemIds: { Set(self.imported) }, hasRoom: { _ in self.room },
        importer: { file in
            if let pause = self.pause, self.pausePath == nil || self.pausePath == file.path { await pause.pause() }
            try Task.checkCancellation()
            self.imported.append(file.path)
            return file.path
        }, waitForManualImport: {
            if let pause = self.manualPause { await pause.pause() }
            try Task.checkCancellation()
        })

    init() throws {
        folder = root.appendingPathComponent("folder")
        bookmarks = LocalFolderBookmarkStore(directory: root.appendingPathComponent("state"))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    func write(_ name: String) throws { try Data([1]).write(to: folder.appendingPathComponent(name)) }
    func remove() { try? FileManager.default.removeItem(at: root) }
}

private struct FolderCoordinatorAccess: LocalFolderAccessing {
    let url: URL
    var counts: FolderAccessCounts? = nil
    func makeBookmark(for url: URL) throws -> Data { Data([1]) }
    func open(_ bookmark: Data) throws -> LocalFolderLease {
        counts?.start()
        return LocalFolderLease(url: url, refreshedBookmark: nil, stop: { counts?.stop() })
    }
}

private final class FolderAccessCounts: @unchecked Sendable {
    private let lock = NSLock()
    private var opened = 0
    private var closed = 0
    var values: [Int] { lock.withLock { [opened, closed] } }
    func start() { lock.withLock { opened += 1 } }
    func stop() { lock.withLock { closed += 1 } }
}
