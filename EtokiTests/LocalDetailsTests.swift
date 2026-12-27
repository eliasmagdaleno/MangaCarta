import Foundation
import Testing
@testable import Etoki

@MainActor @Suite("LocalDetailsTests")
struct LocalDetailsTests {
    // MARK: - Reading a title out of a file name

    @Test(arguments: [
        ("[Group] Some Title v03 (2014) (Digital)", ["Some Title"]),
        ("Some_Title_-_Chapter_12.5", ["Some Title"]),
        ("Some Title #7", ["Some Title"]),
        ("Some Title 05", ["Some Title", "Some Title 05"]),
        ("Area 88", ["Area", "Area 88"]),
        ("20th Century Boys Vol. 2", ["20th Century Boys"]),
        ("Vol 1", []),
        ("001", [])
    ])
    func titlesInAFileName(name: String, titles: [String]) {
        #expect(LocalFilename.titles(in: name) == titles)
    }

    @Test func theReadersWordsAreAskedFirstThenTheFilesOwn() {
        let item = record(series: "File series", writer: "File writer")
        #expect(LocalDetailsQuery(items: [item], edits: nil).titles == ["File series"])
        #expect(LocalDetailsQuery(items: [item], edits: nil).author == "File writer")
        let edited = LocalDetailsQuery(items: [item], edits: LocalDetails(title: "Mine", author: "Me"))
        #expect(edited.titles == ["Mine"])
        #expect(edited.author == "Me")
    }

    @Test func authorsAreComparedByAnySharedName() {
        #expect(LocalDetailsMatch.authorsAgree("Oda Eiichirou", ["Eiichiro Oda"]) == true)
        #expect(LocalDetailsMatch.authorsAgree("Brian K. Vaughan", ["Naoki Urasawa"]) == false)
        #expect(LocalDetailsMatch.authorsAgree("浦沢直樹", ["Naoki Urasawa"]) == nil, "nothing to compare")
        #expect(LocalDetailsMatch.authorsAgree(nil, ["Naoki Urasawa"]) == nil)
        #expect(LocalDetailsMatch.authorsAgree("Naoki Urasawa", []) == nil)
    }

    @Test func matchingByHandStartsFromTheReadersTitle() {
        let item = record(series: "File series")
        #expect(LocalTitleEvidence(items: [item], edited: "Mine").titles == ["Mine", "File series", "file name"])
        #expect(LocalTitleEvidence(items: [item], edited: "File series").titles == ["File series", "file name"])
    }

    // MARK: - Looking up

    @Test func nothingIsLookedUpUntilTheReaderAgrees() async throws {
        let app = try Fixture(record(series: "Series", genres: ["Noir"]))
        defer { app.remove() }
        #expect(app.coordinator.needsAnswer)
        await app.run()
        #expect(app.log.searches.isEmpty)
        #expect(app.genres == ["Noir"], "the file's own genres need no lookup")

        app.coordinator.setOn(false)
        await app.run()
        #expect(app.log.searches.isEmpty)
        #expect(!app.coordinator.needsAnswer, "it is asked once")

        app.coordinator.setOn(true)
        await app.run()
        #expect(app.log.searches == [["Series"]])
    }

    @Test func aFoundEntryFillsThePageButNeverBecomesTheTitlesIdentity() async throws {
        let app = try Fixture(record(series: "Series"))
        defer { app.remove() }
        app.log.candidates = [candidate(7)]
        app.coordinator.setOn(true)
        await app.run()

        #expect(app.details[app.id]?.found?.malID == 7)
        #expect(app.genres == ["Genre 7"])
        #expect(app.coordinator.suggestedMALID(for: app.workID) == 7)
        #expect(app.works.work(app.workID)?.externalIds.mal == nil)
        #expect(app.works.work(app.workID)?.listings.count == 1)
        #expect(app.matches.record(for: app.workID) == nil)
        #expect(app.details.coverURL(for: app.key)?.lastPathComponent == "7.jpg")

        await app.run()
        #expect(app.log.searches.count == 1, "an answered title is not asked about again")
        #expect(LocalDetailsStore(directory: app.directory.url)[app.id]?.found?.malID == 7, "it is kept")
    }

    @Test func entriesWithOneNameAreToldApartByAuthorOrLeftAlone() async throws {
        let app = try Fixture(record(series: "Series"))
        defer { app.remove() }
        app.log.candidates = [candidate(1), candidate(2)]
        app.coordinator.setOn(true)
        await app.run()
        #expect(app.details[app.id]?.found == nil)

        await app.coordinator.edit(app.id, title: "Series", author: "Two Author2", usesFileCover: false)
        await app.coordinator.waitUntilIdle()
        #expect(app.details[app.id]?.title == nil, "the file's own title is not a correction")
        #expect(app.details[app.id]?.found?.malID == 2)
    }

    @Test func aLoneEntryBySomebodyElseIsRefused() async throws {
        let app = try Fixture(record(series: "Series", writer: "Quite Different"))
        defer { app.remove() }
        app.log.candidates = [candidate(1)]
        app.coordinator.setOn(true)
        await app.run()
        #expect(app.details[app.id]?.found == nil)
        #expect(app.details[app.id]?.searchedFor != nil)
    }

    @Test func aRefusedEntryIsNotSuggestedAgain() async throws {
        let app = try Fixture(record(series: "Series", genres: ["Noir"]))
        defer { app.remove() }
        app.log.candidates = [candidate(1)]
        app.coordinator.setOn(true)
        await app.run()
        #expect(app.genres == ["Genre 1"])
        await app.coordinator.reject(1, for: app.id)
        await app.coordinator.waitUntilIdle()
        #expect(app.details[app.id]?.found == nil)
        #expect(app.genres == ["Noir"], "recommendations go back to the file's own genres")
    }

    @Test func aFailedLookupIsTriedAgain() async throws {
        let app = try Fixture(record(series: "Series"))
        defer { app.remove() }
        app.log.fails = true
        app.coordinator.setOn(true)
        await app.run()
        #expect(app.details[app.id]?.searchedFor == nil)
        app.log.fails = false
        app.log.candidates = [candidate(1)]
        await app.run()
        #expect(app.details[app.id]?.found?.malID == 1)
    }

    @Test func oneTitleThatFailsDoesNotHoldUpTheRest() async throws {
        let app = try Fixture(record(series: "Broken"), record(series: "Series", itemID: "second"))
        defer { app.remove() }
        app.log.failingTitle = "Broken"
        app.log.candidates = [candidate(1)]
        app.coordinator.setOn(true)
        await app.run()
        #expect(app.details[app.id]?.found == nil)
        #expect(app.details[app.ids[1]]?.found?.malID == 1)
    }

    @Test func aMatchTheReaderMadeReplacesTheGuess() async throws {
        let app = try Fixture(record(series: "Series"))
        defer { app.remove() }
        app.log.candidates = [candidate(1)]
        app.coordinator.setOn(true)
        await app.run()
        app.matches.save(LocalMatchRecord(localWorkID: app.workID, status: .confirmed, malID: 9))
        await app.run()
        #expect(app.details[app.id]?.found?.malID == 9)
    }

    @Test func aTitleTheReaderEditedShowsInTheLibraryAndIsAskedAbout() async throws {
        let app = try Fixture(record(series: "Sries"))
        defer { app.remove() }
        app.coordinator.setOn(true)
        await app.run()
        await app.coordinator.edit(app.id, title: " Series ", author: "", usesFileCover: true)
        await app.coordinator.waitUntilIdle()
        #expect(app.library.item(for: app.key)?.title == "Series")
        #expect(app.log.searches.last == ["Series"])
        #expect(app.details.coverURL(for: app.key) == nil)

        await app.coordinator.edit(app.id, title: "", author: "", usesFileCover: false)
        #expect(app.library.item(for: app.key)?.title == "Sries", "an empty field means as in the file")
    }

    @Test func deletingTheFileDeletesItsDetails() async throws {
        let app = try Fixture(record(series: "Series"))
        defer { app.remove() }
        app.details.update(app.id) { $0.title = "Mine" }
        try await LocalLibraryDeletion(local: app.local, library: app.library, works: app.works, details: app.details)
            .deleteImportedFile(itemId: "item")
        #expect(app.details[app.id] == nil)
    }

    @Test func anAdultCoverIsNotSafeByDefault() {
        #expect(FoundDetails(detail(1, nsfw: .gray)).isAdult)
        #expect(FoundDetails(detail(1, nsfw: nil)).isAdult)
        #expect(!FoundDetails(detail(1, nsfw: .white)).isAdult)
    }

    @Test func authorsDecodeFromMyAnimeListsShape() throws {
        let json = Data("""
        {"id": 1, "title": "T", "authors": [{"node": {"id": 5, "first_name": "Naoki", "last_name": "Urasawa"}, "role": "Story & Art"},
         {"node": {"id": 6, "first_name": "", "last_name": "CLAMP"}, "role": "Art"}]}
        """.utf8)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        #expect(try decoder.decode(MyAnimeListMangaDetail.self, from: json).authorNames == ["Naoki Urasawa", "CLAMP"])
    }
}

private func record(series: String?, writer: String? = nil, genres: [String] = [],
                    itemID: String = "item") -> LocalItemRecord {
    LocalItemRecord(itemId: itemID, title: "file name", sourceFilename: "file name.cbz", sha256: "x", byteSize: 1,
                    importedAt: Date(), chapters: [LocalChapter(number: 1, title: "1", pageCount: 0, pageFiles: [])],
                    comicInfo: ComicInfo(series: series, title: nil, number: nil, volume: nil, summary: nil,
                                         writer: writer, genres: genres, frontCoverPageIndex: nil))
}

private func candidate(_ id: Int) -> MALEntityResolver.ScoredCandidate {
    .init(malID: id, matchedTitle: "Series", score: 1, titles: ["Series"], isAmbiguous: false)
}

private func detail(_ id: Int, nsfw: MALNSFW? = .white) -> MyAnimeListMangaDetail {
    MyAnimeListMangaDetail(id: id, title: "Entry \(id)", synopsis: "Story \(id)",
                           mainPicture: .init(medium: nil, large: "https://example.com/\(id).jpg"),
                           genres: [.init(id: id, name: "Genre \(id)")], relatedManga: nil, recommendations: nil,
                           nsfw: nsfw, authors: [.init(node: .init(firstName: "Some", lastName: "Author\(id)"))])
}

@MainActor
private struct Fixture {
    @MainActor final class Log {
        var searches: [[String]] = []
        var candidates: [MALEntityResolver.ScoredCandidate] = []
        var fails = false
        var failingTitle: String?
    }

    let directory = TestDirectory("LocalDetails")
    let suite = TestDefaults("LocalDetails")
    let log = Log()
    let local: LocalLibraryStore
    let library: LibraryStore
    let works: WorkStore
    let matches: LocalMatchStore
    let details: LocalDetailsStore
    let coordinator: LocalDetailsCoordinator
    let ids: [String]
    var id: String { ids[0] }
    var key: ListingKey { ListingKey(sourceId: LocalSource.sourceID, mangaId: id) }
    var workID: WorkID { works.workId(for: key)! }
    var genres: [String] { works.work(workID)?.snapshot?.genres.map(\.name) ?? [] }

    init(_ records: LocalItemRecord...) throws {
        for record in records {
            let folder = directory.url.appendingPathComponent("library").appendingPathComponent(record.itemId)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(record).write(to: folder.appendingPathComponent("item.json"))
        }
        local = LocalLibraryStore(root: directory.url.appendingPathComponent("library"))
        works = WorkStore(directory: directory.url)
        library = LibraryStore(defaults: suite.defaults, works: works)
        matches = LocalMatchStore(directory: directory.url)
        details = LocalDetailsStore(directory: directory.url)
        ids = records.map(LocalImportRegistrar.mangaID)
        for (id, record) in zip(ids, records) {
            library.toggle(Manga(id: id, sourceId: LocalSource.sourceID, title: record.comicInfo?.series ?? record.title,
                                 description: "", status: "completed", year: nil, coverURL: nil, malId: nil))
        }
        let log = log
        coordinator = LocalDetailsCoordinator(
            defaults: suite.defaults, details: details, library: library, works: works, matches: matches, local: local,
            search: { work in
                log.searches.append(work.knownTitles)
                if log.fails || work.knownTitles.contains(where: { $0 == log.failingTitle }) { throw URLError(.notConnectedToInternet) }
                return log.candidates
            },
            fetch: { detail($0) }, pause: 0)
    }

    func run() async {
        coordinator.start()
        await coordinator.waitUntilIdle()
    }

    func remove() { directory.remove(); suite.remove() }
}
