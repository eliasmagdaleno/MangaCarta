import Foundation
import Testing
@testable import Etoki

/// The import page's logic: what is searched, what is ticked, and what happens when a Source fails.
@MainActor
final class LibraryImportModelTests {
    private final class Site: MangaSource, @unchecked Sendable {
        let id: String
        var name: String { id }
        let supportsSearch: Bool
        var results: [String: [Manga]] = [:]
        var chapterCounts: [String: Int] = [:]
        var isDown = false
        private let lock = NSLock()
        private var asked: [String] = []
        var searches: [String] { lock.withLock { asked } }

        init(_ id: String = "site", supportsSearch: Bool = true) { self.id = id; self.supportsSearch = supportsSearch }

        func search(title: String, limit: Int, offset: Int) async throws -> [Manga] {
            lock.withLock { asked.append(title) }
            if isDown { throw URLError(.notConnectedToInternet) }
            return results[title] ?? []
        }
        func chapters(mangaId: String) async throws -> [Chapter] {
            guard let count = chapterCounts[mangaId] else { throw URLError(.timedOut) }
            return (0..<count).map { Chapter(id: "\(mangaId)-\($0 + 1)", number: "\($0 + 1)", title: nil) }
        }
        func mangaDetail(id: String) async throws -> MangaDetail { throw URLError(.badURL) }
        func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
        func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
    }

    private let suite = TestDefaults("LibraryImportModelTests")
    private let folder = TestDirectory("LibraryImportModelTests")
    deinit { suite.remove(); folder.remove() }

    private func manga(_ id: String, _ title: String, mal: Int? = nil) -> Manga {
        Manga(id: id, sourceId: "site", title: title, description: "", status: "", year: nil, coverURL: nil, malId: mal,
              contentRating: "safe")
    }

    private func setUp(_ sources: [Site], entries: [MALListEntry], concurrency: Int = 1) async -> (LibraryImportModel, AppComposition) {
        let app = AppComposition(defaults: suite.defaults, directory: folder.url,
                                 registry: SourceRegistry(sources: sources, defaults: suite.defaults),
                                 listingCountDirectory: folder.url.appendingPathComponent("counts"))
        let model = LibraryImportModel(importer: app.libraryImporter, registry: app.registry,
                                       readList: { MALList(entries: entries, isCutShort: false) },
                                       showsAdultContent: { false }, challengeActive: { false }, deadline: 5, concurrency: concurrency)
        await model.loadList()
        return (model, app)
    }

    private func entry(_ id: Int, _ title: String, read: Int = 3) -> MALListEntry {
        LibraryImportListTests.entry(id, title: title, read: read)
    }

    @Test func onlyASureMatchIsTicked() async {
        let site = Site()
        site.results = ["Sure": [manga("s", "Sure", mal: 1)], "Close": [manga("c", "Close")],
                        "Other": [manga("o", "Other", mal: 99)], "Twice": [manga("t1", "Twice"), manga("t2", "Twice")]]
        site.chapterCounts = ["s": 5, "c": 5]
        let (model, app) = await setUp([site], entries: [entry(1, "Sure"), entry(2, "Close"), entry(3, "Other"),
                                                         entry(4, "Twice"), entry(5, "Missing")])
        model.startSearch()
        await model.searchFinished()
        #expect(model.rows.map(\.state) == [.ready, .needsCheck, .notFound, .needsCheck, .notFound])
        #expect(model.rows.filter(\.isTicked).map(\.id) == [1])
        await model.addTicked()
        #expect(app.library.items.map(\.id) == ["s"])
        #expect(model.step == .done)
    }

    @Test func aFailureIsNeverCalledNotFound() async {
        let site = Site()
        site.results = ["No chapters": [manga("n", "No chapters", mal: 1)]]
        let (model, app) = await setUp([site], entries: [entry(1, "No chapters")])
        model.startSearch()
        await model.searchFinished()
        #expect(model.rows.map(\.state) == [.couldNotCheck])
        #expect(app.library.items.isEmpty)
        site.chapterCounts = ["n": 5]
        model.retryFailed()
        await model.searchFinished()
        #expect(model.rows.map(\.state) == [.ready])
    }

    @Test func aSourceThatStopsAnsweringIsLeftAlone() async {
        let site = Site()
        site.isDown = true
        let (model, _) = await setUp([site], entries: (1...200).map { entry($0, "T\($0)") })
        model.startSearch()
        await model.searchFinished()
        #expect(model.stoppedAnswering)
        #expect(site.searches.count == LibraryImportModel.failuresBeforeStopping)
        #expect(model.count(.couldNotCheck) == 200)
    }

    @Test func stoppingKeepsTheRestForLater() async {
        let site = Site()
        let (model, _) = await setUp([site], entries: (1...50).map { entry($0, "T\($0)") })
        model.startSearch()
        model.stop()
        await model.searchFinished()
        #expect(model.count(.waiting) > 0)
        #expect(model.count(.couldNotCheck) == 0)
        model.resumeSearch()
        await model.searchFinished()
        #expect(model.count(.notFound) == 50)
    }

    @Test func savedTitlesAreNotSearchedFor() async {
        let site = Site()
        let (model, app) = await setUp([site], entries: [entry(1, "Saved")])
        app.library.toggle(manga("s", "Saved", mal: 1))
        _ = app.works.setExternalIds(ExternalIDs(mal: 1, anilist: nil), on: app.works.mint(from: manga("s", "Saved", mal: 1)))
        model.startSearch()
        await model.searchFinished()
        #expect(model.rows.map(\.state) == [.alreadySaved])
        #expect(site.searches.isEmpty)
    }

    @Test func aPickByHandIsCheckedAndADifferentTitleIsRefused() async {
        let site = Site()
        site.results = ["Hand": [manga("h", "Hand picked"), manga("d", "Hand", mal: 77)]]
        site.chapterCounts = ["h": 2, "d": 2]
        let (model, app) = await setUp([site], entries: [entry(1, "Listed", read: 9)])
        model.startSearch()
        await model.searchFinished()
        let found = await model.searchByHand("Hand", for: 1) ?? []
        #expect(found.count == 2)
        for choice in found where choice.manga.id == "d" { model.pick(choice, for: 1) }
        #expect(model.rows[0].state == .notFound)
        for choice in found where choice.manga.id == "h" { model.pick(choice, for: 1) }
        await model.chaptersLoaded(for: 1)
        #expect(model.rows[0].canBeAdded)
        #expect(model.rows[0].marks?.chapters(markingAnyway: false).isEmpty == true)
        await model.addTicked()
        #expect(app.library.items.map(\.id) == ["h"])
        #expect(app.history.readMarks.isEmpty)
    }

    @Test func saysWhatIsMissingBeforeAskingMyAnimeList() async {
        let (none, _) = await setUp([], entries: [entry(1, "A")])
        #expect(none.sourceProblem == .noSource && none.list == .notLoaded)
        let (unsearchable, _) = await setUp([Site(supportsSearch: false)], entries: [entry(1, "A")])
        #expect(unsearchable.sourceProblem == .noSearch && unsearchable.list == .notLoaded)
    }

    @Test func aListThatFailsSaysSoAndCanBeReadAgain() async {
        var fails = true
        let app = AppComposition(defaults: suite.defaults, directory: folder.url,
                                 registry: SourceRegistry(sources: [Site()], defaults: suite.defaults))
        let model = LibraryImportModel(importer: app.libraryImporter, registry: app.registry, readList: {
            if fails { throw MALRequestFailure.transient(retryAfter: nil) }
            return MALList(entries: [], isCutShort: false)
        })
        await model.loadList()
        #expect(model.list == .failed("MyAnimeList could not be reached. Nothing was added."))
        fails = false
        await model.loadList()
        #expect(model.list == .loaded(LibraryImportList(MALList(entries: [], isCutShort: false), showAdultContent: false)))
    }
}
