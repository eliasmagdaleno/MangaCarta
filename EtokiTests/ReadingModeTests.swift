import Combine
import Foundation
import Testing
@testable import Etoki

@MainActor
private struct StoreHarness {
    let suite: TestDefaults
    let directory: TestDirectory
    let works: WorkStore
    let store: ReadingModeStore

    init(_ prefix: String, seedDefaults: (UserDefaults) -> Void = { _ in }) {
        suite = TestDefaults(prefix)
        directory = TestDirectory(prefix)
        seedDefaults(suite.defaults)
        works = WorkStore(directory: directory.url)
        store = ReadingModeStore(defaults: suite.defaults, works: works)
    }

    func mint(_ id: String) -> WorkID {
        works.mint(from: Manga(id: id, sourceId: "src", title: id, description: "",
                               status: "ongoing", year: nil, coverURL: nil, malId: nil))
    }

    /// A second store over the same defaults and Works: what the next launch sees.
    func reopened() -> ReadingModeStore { ReadingModeStore(defaults: suite.defaults, works: works) }

    func remove() { suite.remove(); directory.remove() }
}

@Suite("Reading mode store")
@MainActor
struct ReadingModeStoreTests {
    @Test func ownModeBeatsTheDefaultAndNilUsesTheDefault() {
        let h = StoreHarness("ReadingModeStore"); defer { h.remove() }
        let a = h.mint("a"), b = h.mint("b")
        h.store.set(.leftToRight, for: a)
        #expect(h.store.effectiveMode(for: a) == .leftToRight)
        #expect(h.store.effectiveMode(for: b) == .rightToLeft)
        #expect(h.store.effectiveMode(for: nil) == .rightToLeft)
        h.store.defaultMode = .vertical
        #expect(h.store.effectiveMode(for: a) == .leftToRight)
        #expect(h.store.effectiveMode(for: b) == .vertical)
    }

    @Test func setClearAndSeed() {
        let h = StoreHarness("ReadingModeStore"); defer { h.remove() }
        let a = h.mint("a")
        #expect(h.store.seed(.rightToLeft, for: a) == true)
        #expect(h.store.seed(.leftToRight, for: a) == false)
        #expect(h.store.mode(for: a) == .rightToLeft)
        h.store.clear(for: a)
        #expect(h.store.mode(for: a) == nil)
        h.store.set(.rightToLeft, for: a)            // equal to the default, still pinned
        #expect(h.store.mode(for: a) == .rightToLeft)
    }

    @Test func modesPersistAcrossStores() {
        let h = StoreHarness("ReadingModeStore"); defer { h.remove() }
        let a = h.mint("a")
        h.store.set(.vertical, for: a)
        h.store.defaultMode = .leftToRight
        let next = h.reopened()
        #expect(next.mode(for: a) == .vertical)
        #expect(next.defaultMode == .leftToRight)
        #expect(h.suite.defaults.string(forKey: ReadingModeStore.defaultKey) == "leftToRight")
    }

    @Test func unknownRawValuesAreDropped() throws {
        let h = StoreHarness("ReadingModeStore"); defer { h.remove() }
        let good = h.mint("good"), bad = h.mint("bad")
        let data = try JSONEncoder().encode([good.raw.uuidString: "vertical", bad.raw.uuidString: "sideways"])
        h.suite.defaults.set(data, forKey: ReadingModeStore.workModesKey)
        let loaded = h.reopened()
        #expect(loaded.mode(for: good) == .vertical)        // the known entry survives
        #expect(loaded.mode(for: bad) == nil)               // the unknown one is dropped

        let garbage = StoreHarness("ReadingModeStore") {
            $0.set(Data("not json".utf8), forKey: ReadingModeStore.workModesKey)
        }
        defer { garbage.remove() }
        let a = garbage.mint("a")
        #expect(garbage.store.mode(for: a) == nil)
        garbage.store.set(.vertical, for: a)
        #expect(garbage.reopened().mode(for: a) == .vertical)
    }

    @Test func existingGlobalValueBecomesTheDefault() {
        let h = StoreHarness("ReadingModeStore") { $0.set("vertical", forKey: "readingMode") }
        defer { h.remove() }
        #expect(h.store.defaultMode == .vertical)
        #expect(h.store.effectiveMode(for: h.mint("a")) == .vertical)
    }

    @Test func mergedAwayModeFollowsTheSurvivor() {
        let h = StoreHarness("ReadingModeStore"); defer { h.remove() }
        let winner = h.mint("winner"), loser = h.mint("loser")
        h.store.set(.leftToRight, for: loser)
        h.works.merge(loser, into: winner)
        #expect(h.store.mode(for: winner) == .leftToRight)
        #expect(h.store.mode(for: loser) == .leftToRight)   // a stale id resolves too
    }

    @Test func survivorsOwnModeWinsAMerge() {
        let h = StoreHarness("ReadingModeStore"); defer { h.remove() }
        let winner = h.mint("winner"), loser = h.mint("loser")
        h.store.set(.vertical, for: winner)
        h.store.set(.leftToRight, for: loser)
        h.works.merge(loser, into: winner)
        #expect(h.store.mode(for: winner) == .vertical)
        h.store.set(.vertical, for: winner)                // a write re-keys and drops the loser
        let raw = h.suite.defaults.data(forKey: ReadingModeStore.workModesKey)
            .flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
        #expect(raw == [winner.raw.uuidString: "vertical"])
    }

    @Test func aWriteDropsKeysThatResolveToNoWork() throws {
        let h = StoreHarness("ReadingModeStore"); defer { h.remove() }
        let a = h.mint("a")
        let orphan = UUID().uuidString                      // no Work has this id
        let data = try JSONEncoder().encode([orphan: "vertical"])
        h.suite.defaults.set(data, forKey: ReadingModeStore.workModesKey)
        let loaded = h.reopened()
        loaded.set(.leftToRight, for: a)
        let raw = h.suite.defaults.data(forKey: ReadingModeStore.workModesKey)
            .flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
        #expect(raw == [a.raw.uuidString: "leftToRight"])
    }

    @Test func clearOnTheSurvivorAlsoClearsAMergedAwayMode() {
        let h = StoreHarness("ReadingModeStore"); defer { h.remove() }
        let winner = h.mint("winner"), loser = h.mint("loser")
        h.store.set(.leftToRight, for: loser)
        h.works.merge(loser, into: winner)
        h.store.clear(for: winner)
        #expect(h.store.mode(for: winner) == nil)
        #expect(h.reopened().mode(for: winner) == nil)
    }

    @Test func readAfterMergeDoesNotPublish() {
        let h = StoreHarness("ReadingModeStore"); defer { h.remove() }
        let winner = h.mint("winner"), loser = h.mint("loser")
        h.store.set(.leftToRight, for: loser)
        h.works.merge(loser, into: winner)
        var published = 0
        let sink = h.store.objectWillChange.sink { published += 1 }
        _ = h.store.effectiveMode(for: winner)
        _ = h.store.mode(for: winner)
        sink.cancel()
        #expect(published == 0)
    }
}

@Suite("ComicInfo reading mode")
struct ComicInfoReadingModeTests {
    private func info(_ manga: String?) -> ComicInfo? {
        let field = manga.map { "<Manga>\($0)</Manga>" } ?? ""
        return ComicInfo.parse(Data("<ComicInfo><Series>S</Series>\(field)</ComicInfo>".utf8))
    }

    @Test func mangaValuesMapToModes() {
        #expect(info("YesAndRightToLeft")?.readingMode == .rightToLeft)
        #expect(info("No")?.readingMode == .leftToRight)
        #expect(info("Yes")?.readingMode == nil)
        #expect(info("Unknown")?.readingMode == nil)
        #expect(info(nil)?.readingMode == nil)
        #expect(info("YesAndRightToLeft")?.manga == "YesAndRightToLeft")
    }

    @Test func mangaValueMapsCaseInsensitively() {
        #expect(info(" yesandrighttoleft ")?.readingMode == .rightToLeft)
        #expect(info("NO")?.readingMode == .leftToRight)
    }

    @Test func aRecordStoredBeforeTheFieldStillDecodes() throws {
        let old = Data(#"{"series":"S","genres":[]}"#.utf8)
        let decoded = try JSONDecoder().decode(ComicInfo.self, from: old)
        #expect(decoded.series == "S")
        #expect(decoded.manga == nil)
        #expect(decoded.readingMode == nil)
    }
}

@MainActor
private struct SeedingHarness {
    let importer: LocalImportViewModel
    let library: LibraryStore
    let works: WorkStore
    let modes: ReadingModeStore

    init(_ dir: TestDirectory, _ suite: TestDefaults) {
        works = WorkStore(directory: dir.url.appendingPathComponent("works"))
        let store = LocalLibraryStore(root: dir.url.appendingPathComponent("library"))
        let registry = SourceRegistry(sources: [LocalSource(store: store)], defaults: suite.defaults)
        library = LibraryStore(defaults: suite.defaults, works: works, registry: registry)
        modes = ReadingModeStore(defaults: suite.defaults, works: works)
        importer = LocalImportViewModel()
        importer.configure(registry: registry, library: library, works: works, readingModes: modes)
    }
}

@MainActor
private func archive(_ dir: TestDirectory, _ name: String, series: String, manga: String?) throws -> URL {
    try FileManager.default.createDirectory(at: dir.url, withIntermediateDirectories: true)
    let url = dir.url.appendingPathComponent(name)
    let field = manga.map { "<Manga>\($0)</Manga>" } ?? ""
    let xml = "<ComicInfo><Series>\(series)</Series><Number>\(name)</Number>\(field)</ComicInfo>"
    try LocalTestZip.write([("001.png", LocalTestZip.png), ("ComicInfo.xml", Data(xml.utf8))], to: url)
    return url
}

@Suite("Reading mode seeding on import")
@MainActor
struct ReadingModeSeedingTests {
    private func workID(_ works: WorkStore, series: String) -> WorkID? {
        works.workId(for: ListingKey(sourceId: LocalSource.sourceID,
                                     mangaId: LocalSeriesIdentity.seriesID(for: series)))
    }

    @Test func rightToLeftImportSeedsTheWork() async throws {
        let dir = TestDirectory("ReadingModeSeeding"); defer { dir.remove() }
        let suite = TestDefaults("ReadingModeSeeding"); defer { suite.remove() }
        let h = SeedingHarness(dir, suite)
        await h.importer.importFilesAndWait([try archive(dir, "1.cbz", series: "rtl", manga: "YesAndRightToLeft")])
        let id = try #require(workID(h.works, series: "rtl"))
        #expect(h.modes.mode(for: id) == .rightToLeft)
    }

    @Test func laterSeriesFileDoesNotOverwriteSeededMode() async throws {
        let dir = TestDirectory("ReadingModeSeeding"); defer { dir.remove() }
        let suite = TestDefaults("ReadingModeSeeding"); defer { suite.remove() }
        let h = SeedingHarness(dir, suite)
        await h.importer.importFilesAndWait([try archive(dir, "1.cbz", series: "mixed", manga: "YesAndRightToLeft")])
        await h.importer.importFilesAndWait([try archive(dir, "2.cbz", series: "mixed", manga: "No")])
        let id = try #require(workID(h.works, series: "mixed"))
        #expect(h.modes.mode(for: id) == .rightToLeft)
    }

    @Test func importLeavesAnExistingModeAlone() async throws {
        let dir = TestDirectory("ReadingModeSeeding"); defer { dir.remove() }
        let suite = TestDefaults("ReadingModeSeeding"); defer { suite.remove() }
        let h = SeedingHarness(dir, suite)
        await h.importer.importFilesAndWait([try archive(dir, "1.cbz", series: "chosen", manga: nil)])
        let id = try #require(workID(h.works, series: "chosen"))
        #expect(h.modes.mode(for: id) == nil)                 // no Manga field: nothing seeded
        h.modes.set(.vertical, for: id)
        await h.importer.importFilesAndWait([try archive(dir, "2.cbz", series: "chosen", manga: "No")])
        #expect(h.modes.mode(for: id) == .vertical)
    }
}

/// A Source's `detail.readingMode` (ADR-0003 Amendment 12, ADR-0026 Amendment 1).
@Suite("Reading mode: Source hints")
@MainActor
struct ReadingModeSourceHintTests {
    private func key(_ id: String) -> ListingKey { ListingKey(sourceId: "src", mangaId: id) }

    @Test func aHintSeedsAnExistingWorkWithNoModeOfItsOwn() {
        let h = StoreHarness("ReadingModeHint"); defer { h.remove() }
        let a = h.mint("a")
        h.store.noteSourceHint(.vertical, for: key("a"))
        #expect(h.store.mode(for: a) == .vertical)
        #expect(h.reopened().mode(for: a) == .vertical)
    }

    @Test func aHintNeverOverridesTheReadersOwnMode() {
        let h = StoreHarness("ReadingModeHint"); defer { h.remove() }
        let a = h.mint("a")
        h.store.set(.leftToRight, for: a)
        h.store.noteSourceHint(.vertical, for: key("a"))
        #expect(h.store.mode(for: a) == .leftToRight)
    }

    @Test func aHintSeedsOnlyOnceSoDefaultStaysChosen() {
        let h = StoreHarness("ReadingModeHint"); defer { h.remove() }
        let a = h.mint("a")
        h.store.noteSourceHint(.vertical, for: key("a"))
        h.store.clear(for: a)                                   // the reader picks "Default"
        h.store.noteSourceHint(.vertical, for: key("a"))        // the detail page loads again
        #expect(h.store.mode(for: a) == nil)
        h.reopened().noteSourceHint(.vertical, for: key("a"))   // and after a relaunch
        #expect(h.reopened().mode(for: a) == nil)
    }

    @Test func aHintForAnUnmintedTitleIsStagedAndCommittedOnMint() {
        let h = StoreHarness("ReadingModeHint"); defer { h.remove() }
        h.store.noteSourceHint(.vertical, for: key("a"))
        // Before the first read the reader already opens in the hinted mode...
        #expect(h.store.effectiveMode(for: nil, listing: key("a")) == .vertical)
        #expect(h.store.effectiveMode(for: nil, listing: key("b")) == .rightToLeft)
        h.store.commitStagedHint(for: key("a"))                 // no Work yet: nothing to seed
        #expect(h.store.effectiveMode(for: nil, listing: key("a")) == .vertical)
        // ...and the first page turn's mint makes it the Work's own.
        let a = h.mint("a")
        h.store.commitStagedHint(for: key("a"))
        #expect(h.store.mode(for: a) == .vertical)
        #expect(h.reopened().mode(for: a) == .vertical)
    }

    @Test func aStagedHintDoesNotOverrideAModeSetAfterMint() {
        let h = StoreHarness("ReadingModeHint"); defer { h.remove() }
        h.store.noteSourceHint(.vertical, for: key("a"))
        let a = h.mint("a")
        h.store.set(.leftToRight, for: a)
        #expect(h.store.effectiveMode(for: a, listing: key("a")) == .leftToRight)
        h.store.commitStagedHint(for: key("a"))
        #expect(h.store.mode(for: a) == .leftToRight)
    }

    @Test func aMissingHintChangesNothing() {
        let h = StoreHarness("ReadingModeHint"); defer { h.remove() }
        let a = h.mint("a")
        h.store.noteSourceHint(nil, for: key("a"))
        #expect(h.store.mode(for: a) == nil)
        // and leaves the Work free to take a real hint later
        h.store.noteSourceHint(.vertical, for: key("a"))
        #expect(h.store.mode(for: a) == .vertical)
    }

    @Test func aMergedAwayHintedWorkCountsAsHinted() {
        let h = StoreHarness("ReadingModeHint"); defer { h.remove() }
        let loser = h.mint("a"), winner = h.mint("b")
        h.store.noteSourceHint(.vertical, for: key("a"))
        h.store.clear(for: loser)
        #expect(h.works.merge(loser, into: winner))
        h.store.noteSourceHint(.vertical, for: key("b"))
        #expect(h.store.mode(for: winner) == nil)
    }
}

@Suite @MainActor struct ReadingModeTests {
    @Test func epubDirectionSeedsOnlyAnUnsetMode() async throws {
        let dir = TestDirectory("EPUBMode"); defer { dir.remove() }
        let suite = TestDefaults("EPUBMode"); defer { suite.remove() }
        let h = SeedingHarness(dir, suite)
        try FileManager.default.createDirectory(at: dir.url, withIntermediateDirectories: true)
        let url = dir.url.appendingPathComponent("First.epub")
        try EPUBImportTests.book(metadata: "<meta name='calibre:series' content='Saga'/>",
                                 direction: "page-progression-direction='ltr'").write(to: url)
        await h.importer.importFilesAndWait([url])
        let key = ListingKey(sourceId: LocalSource.sourceID, mangaId: LocalSeriesIdentity.seriesID(for: "saga"))
        let work = try #require(h.works.workId(for: key))
        #expect(h.modes.mode(for: work) == .leftToRight)
        h.modes.set(.vertical, for: work)
        try EPUBImportTests.book(metadata: "<meta name='calibre:series' content='Saga'/>",
                                 direction: "page-progression-direction='rtl'").write(to: url)
        await h.importer.importFilesAndWait([url])
        #expect(h.modes.mode(for: work) == .vertical)
    }

    @Test func comicInfoDirectionWins() async throws {
        let dir = TestDirectory("EPUBMode"); defer { dir.remove() }
        let suite = TestDefaults("EPUBMode"); defer { suite.remove() }
        let h = SeedingHarness(dir, suite)
        try FileManager.default.createDirectory(at: dir.url, withIntermediateDirectories: true)
        for (index, manga) in ["No", "YesAndRightToLeft", "Unknown"].enumerated() {
            let series = "Saga\(index)", url = dir.url.appendingPathComponent("\(index).epub")
            try EPUBImportTests.book(comicInfo: "<ComicInfo><Series>\(series)</Series><Manga>\(manga)</Manga></ComicInfo>",
                                     direction: "page-progression-direction='rtl'").write(to: url)
            await h.importer.importFilesAndWait([url])
            let key = ListingKey(sourceId: LocalSource.sourceID,
                                 mangaId: LocalSeriesIdentity.seriesID(for: series.lowercased()))
            let work = try #require(h.works.workId(for: key))
            #expect(h.modes.mode(for: work) == (index == 0 ? .leftToRight : .rightToLeft))
        }
    }

    /// ADR-0026 Amendment 3.
    @Test(arguments: [
        (["Action", "Long Strip"], ReadingMode.vertical),
        (["webtoons"], .vertical),
        ([" Webtoon "], .vertical),
        (["Manhwa", "Web Comic", "Full Color"], nil),
        (["4-Koma"], nil),
        ([], nil)
    ] as [([String], ReadingMode?)])
    func onlyALongStripTagHints(tags: [String], expected: ReadingMode?) {
        #expect(ReadingMode.hinted(byTags: tags) == expected)
    }

    private struct TaggedSource: MangaSource {
        let id = "src"
        let name = "src"
        let isNSFW = false
        var sent: ReadingMode?

        func mangaDetail(id: String) async throws -> MangaDetail {
            MangaDetail(description: "", authors: [], tags: [Tag(id: nil, name: "Long Strip", group: nil)],
                        contentRating: nil, readingMode: sent)
        }
        func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
        func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
        func chapters(mangaId: String) async throws -> [Chapter] { [] }
        func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
    }

    @Test(arguments: [(nil, .vertical), (.leftToRight, .leftToRight)] as [(ReadingMode?, ReadingMode)])
    func whatTheSourceSendsBeatsItsTags(sent: ReadingMode?, expected: ReadingMode) async {
        let manga = Manga(id: "a", sourceId: "src", title: "A", description: "", status: "", year: nil,
                          coverURL: nil, malId: nil)
        let vm = MangaDetailViewModel(manga: manga, source: TaggedSource(sent: sent))
        await vm.loadAsync()
        #expect(vm.readingModeHint == expected)
    }
}
