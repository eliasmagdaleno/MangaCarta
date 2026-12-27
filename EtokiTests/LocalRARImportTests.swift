import Foundation
import Testing
import UIKit
@testable import Etoki

/// RAR through the production `importArchive` transaction. The C decoder is replaced at the
/// `RARArchiveSession` seam (`FakeRARDriver`) or, for buffer/disk probes, at the reader seam;
/// the real-fixture tests run Cunrar itself. No fixture here has a real image page (see
/// Fixtures/RAR-PROVENANCE.md), so page-level behaviour is driven through the fakes.
@Suite struct LocalRARImportTests {
    // MARK: Helpers

    static func png(width: Int, height: Int, red: CGFloat) -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: width, height: height)).pngData { context in
            UIColor(red: red, green: 0.3, blue: 0.5, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    /// PNG magic followed by garbage: passes the selector's sniff, fails to decode.
    static let undecodablePNG = Data([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]) + Data(repeating: 7, count: 40)

    static func comicInfo(series: String, number: String, frontCover: Int? = nil) -> Data {
        let pages = frontCover.map { "<Pages><Page Image=\"\($0)\" Type=\"FrontCover\"/></Pages>" } ?? ""
        return Data("<ComicInfo><Series>\(series)</Series><Number>\(number)</Number>\(pages)</ComicInfo>".utf8)
    }

    struct Fixture {
        let root: URL
        init() throws {
            root = TestDirectory("LocalRARImportTests").url
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        }
        var library: URL { root.appendingPathComponent("library") }
        /// A file the sniffer routes to RAR (RAR5 magic); the fake driver supplies its members.
        func rarFile(_ name: String, tag: String = UUID().uuidString) throws -> URL {
            let url = root.appendingPathComponent(name)
            try (Data(LocalArchiveFormatSniffer.rar5Magic) + Data(tag.utf8)).write(to: url)
            return url
        }
        func itemDirectories() -> [URL] {
            ((try? FileManager.default.contentsOfDirectory(at: library, includingPropertiesForKeys: nil)) ?? [])
                .filter { $0.lastPathComponent != ".staging" }
        }
        func stagingIsEmpty() -> Bool {
            let staging = library.appendingPathComponent(".staging")
            return ((try? FileManager.default.contentsOfDirectory(atPath: staging.path)) ?? []).isEmpty
        }
        func cleanup() { try? FileManager.default.removeItem(at: root) }
    }

    static let plenty: @Sendable (URL) throws -> UInt64 = { _ in UInt64.max / 2 }

    final class Box<T>: @unchecked Sendable {
        private let lock = NSLock()
        private var value: T
        init(_ value: T) { self.value = value }
        func with<R>(_ body: (inout T) -> R) -> R { lock.lock(); defer { lock.unlock() }; return body(&value) }
        var current: T { with { $0 } }
    }

    // MARK: Import

    @Test func importsRARPagesRecordCoverAndProgress() async throws {
        let fixture = try Fixture(); defer { fixture.cleanup() }
        let page1 = Self.png(width: 2, height: 3, red: 0.1), page2 = Self.png(width: 4, height: 1, red: 0.9)
        let driver = FakeRARDriver(files: [("002.png", page2), ("001.png", page1),
                                           ("ComicInfo.xml", Self.comicInfo(series: "Rar Saga", number: "4"))])
        let store = LocalLibraryStore(root: fixture.library, availableCapacity: Self.plenty, rarDriver: driver,
                                      rarGate: RARDecodeGate())
        let events = Box<[LocalImportProgress]>([])
        let source = try fixture.rarFile("Rar_Book.cbr")

        let result = try await store.importArchive(at: source) { progress in events.with { $0.append(progress) } }

        guard case .imported(let record) = result else { Issue.record("expected import"); return }
        #expect(record.format == .rar)
        #expect(record.displayFormat == .rar)
        #expect(record.title == "Rar Saga")
        #expect(record.sourceFilename == "Rar_Book.cbr")
        #expect(record.chapters.map(\.pageCount) == [2])
        let pages = await store.pageURLs(itemId: record.itemId, chapter: 1)
        #expect(try pages.map { try Data(contentsOf: $0) } == [page1, page2])
        let cover = try #require(await store.coverURL(itemId: record.itemId))
        #expect(UIImage(contentsOfFile: cover.path) != nil)
        let json = try Data(contentsOf: fixture.library.appendingPathComponent(record.itemId).appendingPathComponent("item.json"))
        #expect(try JSONDecoder().decode(LocalItemRecord.self, from: json).format == .rar)
        #expect(events.current == [LocalImportProgress(fileName: "Rar_Book.cbr", completed: 1, total: 2, format: .rar),
                                   LocalImportProgress(fileName: "Rar_Book.cbr", completed: 2, total: 2, format: .rar)])
        #expect(fixture.stagingIsEmpty())
        #expect(driver.maxOpen == 1)
    }

    @Test func realRARFixturesRouteThroughTheStore() async throws {
        let fixture = try Fixture(); defer { fixture.cleanup() }
        let store = LocalLibraryStore(root: fixture.library, availableCapacity: Self.plenty, rarGate: RARDecodeGate())
        let text = fixture.root.appendingPathComponent("text.cbr")
        try FileManager.default.copyItem(at: RARArchiveReaderTests.fixture("unrar-test"), to: text)
        await #expect(throws: LocalImportError.noImages) { try await store.importArchive(at: text) }
        for name in ["unrar-encrypted-header", "unrar-encrypted.v5", "unrar-encrypted-header.v5"] {
            let locked = fixture.root.appendingPathComponent("\(name).rar")
            try FileManager.default.copyItem(at: RARArchiveReaderTests.fixture(name), to: locked)
            await #expect(throws: LocalImportError.passwordProtectedArchive) { try await store.importArchive(at: locked) }
        }
        let broken = fixture.root.appendingPathComponent("broken.cbr")
        try FileManager.default.copyItem(at: RARArchiveReaderTests.fixture("unrar-brokenheader"), to: broken)
        await #expect(throws: LocalImportError.unreadableRAR(.corrupt)) { try await store.importArchive(at: broken) }
        #expect(fixture.itemDirectories().isEmpty)
        #expect(fixture.stagingIsEmpty())
    }

    @Test func multiVolumeArchiveIsRefusedWithItsOwnError() async throws {
        let fixture = try Fixture(); defer { fixture.cleanup() }
        let driver = FakeRARDriver(files: [("001.png", Self.png(width: 1, height: 1, red: 0.5))])
        driver.archiveFlags = RARConstants.archiveVolume | RARConstants.archiveFirstVolume
        let store = LocalLibraryStore(root: fixture.library, availableCapacity: Self.plenty, rarDriver: driver,
                                      rarGate: RARDecodeGate())
        await #expect(throws: LocalImportError.multiVolumeArchive) { try await store.importArchive(at: try fixture.rarFile("v.part1.rar")) }
        #expect(fixture.itemDirectories().isEmpty)
    }

    @Test func rarCoverMetadataFallsBack() async throws {
        let fixture = try Fixture(); defer { fixture.cleanup() }
        let driver = FakeRARDriver(files: [("001.png", Self.png(width: 2, height: 6, red: 0.1)),
                                           ("002.png", Self.png(width: 6, height: 2, red: 0.9)),
                                           ("ComicInfo.xml", Self.comicInfo(series: "Cover", number: "1", frontCover: 9))])
        let store = LocalLibraryStore(root: fixture.library, availableCapacity: Self.plenty, rarDriver: driver,
                                      rarGate: RARDecodeGate())
        guard case .imported(let record) = try await store.importArchive(at: try fixture.rarFile("cover.cbr")) else {
            Issue.record("expected import"); return
        }
        let cover = try #require(await store.coverURL(itemId: record.itemId).flatMap { UIImage(contentsOfFile: $0.path) })
        #expect(cover.size.height > cover.size.width)
    }

    // MARK: Series, deletion and history

    @MainActor @Test func rarComicInfoGroupsWithExistingZIPSeries() async throws {
        let fixture = try Fixture(); defer { fixture.cleanup() }
        let zip = fixture.root.appendingPathComponent("v1.cbz")
        try LocalTestZip.write([("001.png", LocalTestZip.png),
                                ("ComicInfo.xml", Self.comicInfo(series: "Saga", number: "1"))], to: zip)
        let driver = FakeRARDriver(files: [("001.png", Self.png(width: 1, height: 1, red: 0.2)),
                                           ("ComicInfo.xml", Self.comicInfo(series: " saga ", number: "2"))])
        let store = LocalLibraryStore(root: fixture.library, availableCapacity: Self.plenty, rarDriver: driver,
                                      rarGate: RARDecodeGate())
        let suite = TestDefaults("local-rar-series")
        defer { suite.remove() }
        let (importer, library, _) = Self.importer(root: fixture.root, store: store, suite: suite)

        await importer.importFilesAndWait([zip, try fixture.rarFile("v2.cbr")])

        #expect(importer.errors.isEmpty)
        let seriesID = LocalSeriesIdentity.seriesID(for: "saga")
        #expect(library.items.count == 1)
        #expect(library.item(for: seriesID) != nil)
        let chapters = try await LocalSource(store: store).chapters(mangaId: seriesID)
        #expect(chapters.map(\.number) == ["1", "2"])
        #expect(await store.allRecords().map(\.format).sorted { $0.rawValue < $1.rawValue } == [.rar, .zip])
    }

    @MainActor @Test func rarDeleteAndReimportRestoresHistory() async throws {
        let fixture = try Fixture(); defer { fixture.cleanup() }
        let driver = FakeRARDriver(files: [("001.png", Self.png(width: 1, height: 1, red: 0.2)),
                                           ("ComicInfo.xml", Self.comicInfo(series: "Read Rar", number: "1"))])
        let store = LocalLibraryStore(root: fixture.library, availableCapacity: Self.plenty, rarDriver: driver,
                                      rarGate: RARDecodeGate())
        let suite = TestDefaults("local-rar-history")
        defer { suite.remove() }
        let (importer, library, works) = Self.importer(root: fixture.root, store: store, suite: suite)
        let archive = try fixture.rarFile("read.cbr", tag: "stable")
        await importer.importFilesAndWait([archive])
        let seriesID = LocalSeriesIdentity.seriesID(for: "read rar")
        let source = LocalSource(store: store)
        let listing = Manga(id: seriesID, sourceId: LocalSource.sourceID, title: "Read Rar", description: "",
                            status: "completed", year: nil, coverURL: nil, malId: nil)
        let chapter = try #require(try await source.chapters(mangaId: seriesID).first)
        let history = HistoryStore(defaults: suite.defaults, works: works)
        history.markRead(manga: listing, chapter: chapter)

        try await LocalLibraryDeletion(local: store, library: library, works: works).delete(itemId: seriesID)
        #expect(fixture.itemDirectories().isEmpty)
        await importer.importFilesAndWait([archive])

        let restored = try #require(try await source.chapters(mangaId: seriesID).first)
        #expect(restored.id == chapter.id)
        #expect(history.isRead(chapterId: restored.id))
        #expect(library.item(for: seriesID) != nil)
    }

    @MainActor
    static func importer(root: URL, store: LocalLibraryStore,
                         suite: TestDefaults) -> (LocalImportViewModel, LibraryStore, WorkStore) {
        let works = WorkStore(directory: root.appendingPathComponent("works"))
        let registry = SourceRegistry(sources: [LocalSource(store: store)], defaults: suite.defaults)
        let library = LibraryStore(defaults: suite.defaults, works: works, registry: registry)
        let importer = LocalImportViewModel()
        importer.configure(registry: registry, library: library, works: works,
                           readingModes: ReadingModeStore(defaults: suite.defaults, works: works))
        return (importer, library, works)
    }

    // MARK: Failure and rollback

    @Test func rarUndecodablePageRejectsWholeImport() async throws {
        let fixture = try Fixture(); defer { fixture.cleanup() }
        let driver = FakeRARDriver(files: [("001.png", Self.png(width: 1, height: 1, red: 0.2)),
                                           ("002.png", Self.undecodablePNG)])
        let store = LocalLibraryStore(root: fixture.library, availableCapacity: Self.plenty, rarDriver: driver,
                                      rarGate: RARDecodeGate())
        await #expect(throws: LocalImportError.unreadableRAR(.corrupt)) {
            try await store.importArchive(at: try fixture.rarFile("bad.cbr"))
        }
        #expect(fixture.itemDirectories().isEmpty)
        #expect(fixture.stagingIsEmpty())
        #expect(await store.allRecords().isEmpty)
    }

    @Test func rarCancelledOrFailedImportRollsBack() async throws {
        let fixture = try Fixture(); defer { fixture.cleanup() }
        let keep = fixture.root.appendingPathComponent("keep.cbz")
        try LocalTestZip.write([("001.png", LocalTestZip.png)], to: keep)
        let pages = (1...3).map { (String(format: "%03d.png", $0), Self.png(width: 1, height: 1, red: CGFloat($0) / 4)) }
        let driver = FakeRARDriver(files: pages)
        let store = LocalLibraryStore(root: fixture.library, availableCapacity: Self.plenty, rarDriver: driver,
                                      rarGate: RARDecodeGate())
        guard case .imported(let kept) = try await store.importArchive(at: keep) else { Issue.record("zip import"); return }

        // A later page fails to decode: everything written for this item goes.
        driver.payloads[2] = Self.undecodablePNG
        await #expect(throws: LocalImportError.unreadableRAR(.corrupt)) {
            try await store.importArchive(at: try fixture.rarFile("fails.cbr"))
        }
        #expect(fixture.itemDirectories().map(\.lastPathComponent) == [kept.itemId])
        #expect(fixture.stagingIsEmpty())

        // Cancelled from inside the decoder callback while a later page is being extracted.
        driver.payloads[2] = pages[2].1
        let task = Box<Task<LocalImportResult, Error>?>(nil)
        let extracted = Box(0)
        driver.onTest = { ordinal in
            if ordinal == 1, extracted.with({ $0 += 1; return $0 }) > 1 { task.current?.cancel() }
        }
        let source = try fixture.rarFile("cancel.cbr")
        let started = Task { try await store.importArchive(at: source) }
        task.with { $0 = started }
        await #expect(throws: LocalImportError.cancelled) { try await started.value }
        #expect(fixture.itemDirectories().map(\.lastPathComponent) == [kept.itemId])
        #expect(fixture.stagingIsEmpty())
        #expect(await store.allRecords().map(\.itemId) == [kept.itemId])
    }

    // MARK: Capacity

    @Test func rarSpaceCheckedBeforeEachExtraction() async throws {
        let fixture = try Fixture(); defer { fixture.cleanup() }
        let pages = (1...3).map { (String(format: "%03d.png", $0), Self.png(width: 1, height: 1, red: CGFloat($0) / 4)) }
        let declared = UInt64(pages.reduce(0) { $0 + $1.1.count })
        let calls = Box(0)
        let failAt = Box<Int?>(nil)
        let capacity: @Sendable (URL) throws -> UInt64 = { _ in
            let call = calls.with { $0 += 1; return $0 }
            return call == failAt.current ? 0 : declared + localImportStagingReserve
        }
        let driver = FakeRARDriver(files: pages)
        let store = LocalLibraryStore(root: fixture.library, availableCapacity: capacity, rarDriver: driver,
                                      rarGate: RARDecodeGate())

        // Exactly enough: one check after listing, one after selection, one before each page.
        guard case .imported = try await store.importArchive(at: try fixture.rarFile("fits.cbr")) else {
            Issue.record("expected import"); return
        }
        #expect(calls.current == 2 + pages.count)

        // Space vanishes before the second page: nothing is committed.
        calls.with { $0 = 0 }
        failAt.with { $0 = 4 }
        await #expect(throws: LocalImportError.insufficientSpace) {
            try await store.importArchive(at: try fixture.rarFile("second.cbr"))
        }
        #expect(calls.current == 4)
        #expect(fixture.itemDirectories().count == 1)
        #expect(fixture.stagingIsEmpty())

        // One byte short of the declared output plus the reserve fails before any decoding.
        let short = LocalLibraryStore(root: fixture.root.appendingPathComponent("short"),
                                      availableCapacity: { _ in declared + localImportStagingReserve - 1 },
                                      rarDriver: driver, rarGate: RARDecodeGate())
        await #expect(throws: LocalImportError.insufficientSpace) {
            try await short.importArchive(at: try fixture.rarFile("short.cbr"))
        }

        // Unknown capacity is a failure, never unlimited.
        let unknown = LocalLibraryStore(root: fixture.root.appendingPathComponent("unknown"),
                                        availableCapacity: { _ in throw CocoaError(.fileReadUnknown) },
                                        rarDriver: driver, rarGate: RARDecodeGate())
        await #expect(throws: LocalImportError.insufficientSpace) {
            try await unknown.importArchive(at: try fixture.rarFile("unknown.cbr"))
        }
    }

    @Test func rarWriteOutOfSpaceMapsCorrectly() async throws {
        let fixture = try Fixture(); defer { fixture.cleanup() }
        let reader = ProbeReader(pages: [Self.png(width: 1, height: 1, red: 0.4)], failWith: CocoaError(.fileWriteOutOfSpace))
        let store = LocalLibraryStore(root: fixture.library, availableCapacity: Self.plenty,
                                      rarReader: { _ in reader }, rarGate: RARDecodeGate())
        await #expect(throws: LocalImportError.insufficientSpace) {
            try await store.importArchive(at: try fixture.rarFile("full.cbr"))
        }
        #expect(fixture.itemDirectories().isEmpty)
        #expect(fixture.stagingIsEmpty())
    }

    // MARK: Memory and serialization

    @Test func rarImportHasOnePageBuffer() async throws {
        let fixture = try Fixture(); defer { fixture.cleanup() }
        let pages = (1...4).map { Self.png(width: 3, height: 3, red: CGFloat($0) / 5) }
        let reader = ProbeReader(pages: pages)
        let store = LocalLibraryStore(root: fixture.library, availableCapacity: Self.plenty,
                                      rarReader: { _ in reader }, rarGate: RARDecodeGate())
        guard case .imported(let record) = try await store.importArchive(at: try fixture.rarFile("probe.cbr")) else {
            Issue.record("expected import"); return
        }
        #expect(record.chapters.map(\.pageCount) == [4])
        #expect(reader.served == 4)
        #expect(reader.livePagesAtEachRead == [0, 0, 0, 0])
        #expect(reader.live == 0)
    }

    @Test func rarImportsAreSerializedThroughTheGate() async throws {
        let fixture = try Fixture(); defer { fixture.cleanup() }
        let gate = RARDecodeGate()
        let first = FakeRARDriver(files: [("001.png", Self.png(width: 1, height: 1, red: 0.1))])
        let second = FakeRARDriver(files: [("001.png", Self.png(width: 1, height: 1, red: 0.6))])
        let hold = (opened: DispatchSemaphore(value: 0), release: DispatchSemaphore(value: 0))
        first.holdOpen = hold
        let storeA = LocalLibraryStore(root: fixture.root.appendingPathComponent("a"), availableCapacity: Self.plenty,
                                       rarDriver: first, rarGate: gate)
        let storeB = LocalLibraryStore(root: fixture.root.appendingPathComponent("b"), availableCapacity: Self.plenty,
                                       rarDriver: second, rarGate: gate)
        let sourceA = try fixture.rarFile("a.cbr"), sourceB = try fixture.rarFile("b.cbr")

        let importA = Task { try await storeA.importArchive(at: sourceA) }
        await Task.detached { hold.opened.wait() }.value
        let importB = Task { try await storeB.importArchive(at: sourceB) }
        var waiting = 0
        for _ in 0..<500 where waiting == 0 {
            waiting = await gate.waiterCount
            if waiting == 0 { try await Task.sleep(nanoseconds: 10_000_000) }
        }
        #expect(waiting == 1)
        #expect(second.openCount == 0 && second.maxOpen == 0)
        hold.release.signal()

        guard case .imported = try await importA.value, case .imported = try await importB.value else {
            Issue.record("expected both imports"); return
        }
        #expect(await gate.waiterCount == 0)
        #expect(await gate.isBusy == false)
    }
}

/// A reader over in-memory pages whose bytes are handed out without copying and counted until
/// freed, so a page the importer keeps alive past the next read is visible.
final class ProbeReader: LocalArchiveReading, @unchecked Sendable {
    private let pages: [Data]
    private let failWith: Error?
    private let lock = NSLock()
    private var liveCount = 0
    private var servedCount = 0
    private var observed: [Int] = []

    init(pages: [Data], failWith: Error? = nil) { self.pages = pages; self.failWith = failWith }

    var live: Int { lock.lock(); defer { lock.unlock() }; return liveCount }
    var served: Int { lock.lock(); defer { lock.unlock() }; return servedCount }
    var livePagesAtEachRead: [Int] { lock.lock(); defer { lock.unlock() }; return observed }

    func entries() -> [LocalArchiveEntry] {
        pages.enumerated().map {
            LocalArchiveEntry(index: $0.offset, path: String(format: "%03d.png", $0.offset + 1), isDirectory: false,
                              compressedSize: UInt64($0.element.count), uncompressedSize: UInt64($0.element.count))
        }
    }

    func chapters() -> [LocalArchiveChapter] { [LocalArchiveChapter(name: "Root", pages: entries())] }

    func data(for entry: LocalArchiveEntry) throws -> Data {
        if let failWith { throw failWith }
        let source = pages[entry.index]
        let pointer = UnsafeMutableRawPointer.allocate(byteCount: source.count, alignment: 1)
        source.copyBytes(to: pointer.assumingMemoryBound(to: UInt8.self), count: source.count)
        lock.lock(); observed.append(liveCount); liveCount += 1; servedCount += 1; lock.unlock()
        return Data(bytesNoCopy: pointer, count: source.count, deallocator: .custom { [weak self] pointer, _ in
            pointer.deallocate()
            guard let self else { return }
            self.lock.lock(); self.liveCount -= 1; self.lock.unlock()
        })
    }
}
