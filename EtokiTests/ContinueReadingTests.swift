import Foundation
import Testing
@testable import Etoki

/// What Home's Continue reading card offers.
@MainActor
@Suite("Continue reading")
struct ContinueReadingTests {
    @Test("A half-read chapter resumes at its saved page")
    func inProgressResumes() throws {
        let fixture = Fixture()
        defer { fixture.remove() }
        fixture.read(fixture.manga("a"), chapter: "3", page: 11, of: 24)

        let choice = try #require(fixture.choose())
        #expect(choice.step == .resume)
        #expect(choice.entry.position == ReadingPosition(page: 11))
        #expect(choice.detail == "Chapter 3, page 12 of 24")
        #expect(choice.actionTitle == "Continue")
        #expect(choice.progress == 0.5)
    }

    @Test("A finished chapter offers the next unread one that is already known")
    func finishedOffersNextKnownChapter() throws {
        let fixture = Fixture()
        defer { fixture.remove() }
        let manga = fixture.manga("a")
        fixture.finish(manga, chapter: "1")
        fixture.know(manga, chapters: ["1", "2", "3"])

        let choice = try #require(fixture.choose())
        #expect(choice.step == .next(chapter: try #require(ChapterOrdinal.parse("2"))))
        #expect(choice.detail == "Finished chapter 1. Chapter 2 is next.")
        #expect(choice.actionTitle == "Open title")
        #expect(choice.progress == nil)
    }

    @Test("Chapter numbers saved in the library count as known")
    func libraryChaptersCountAsKnown() throws {
        let fixture = Fixture()
        defer { fixture.remove() }
        let manga = fixture.manga("a")
        fixture.library.toggle(manga)
        fixture.library.setChapterNumbers(["1", "2"], for: manga.id)
        fixture.finish(manga, chapter: "1")

        #expect(fixture.choose()?.step == .next(chapter: try #require(ChapterOrdinal.parse("2"))))
    }

    @Test("A finished chapter with nothing later known offers nothing")
    func finishedWithNothingLater() {
        let fixture = Fixture()
        defer { fixture.remove() }
        let manga = fixture.manga("a")
        fixture.know(manga, chapters: ["1", "2"])
        fixture.finish(manga, chapter: "2")
        #expect(fixture.choose() == nil)
    }

    @Test("Later chapters already read are skipped")
    func laterChapterAlreadyRead() throws {
        let fixture = Fixture()
        defer { fixture.remove() }
        let manga = fixture.manga("a")
        fixture.know(manga, chapters: ["1", "2", "3"])
        fixture.finish(manga, chapter: "1")
        fixture.history.markRead(manga: manga, chapter: Chapter(id: "a-2", number: "2", title: nil))
        #expect(fixture.choose()?.step == .next(chapter: try #require(ChapterOrdinal.parse("3"))))

        fixture.history.markRead(manga: manga, chapter: Chapter(id: "a-3", number: "3", title: nil))
        #expect(fixture.choose() == nil)
    }

    @Test("A title with nothing left gives way to the one read before it")
    func fallsBackToTheOlderTitle() {
        let fixture = Fixture()
        defer { fixture.remove() }
        fixture.read(fixture.manga("older"), chapter: "1", page: 2, of: 10)
        fixture.finish(fixture.manga("newer"), chapter: "1")
        #expect(fixture.choose()?.entry.mangaId == "older")
    }

    @Test("An older half-read chapter of a title that moved on is ignored")
    func olderHalfReadChapterIgnored() {
        let fixture = Fixture()
        defer { fixture.remove() }
        let manga = fixture.manga("a")
        fixture.read(manga, chapter: "1", page: 2, of: 10)
        fixture.finish(manga, chapter: "2")
        #expect(fixture.choose() == nil)
    }

    @Test("Two Listings of one Work are one title: the newer entry decides, read state is shared")
    func twoListingsOfOneWork() throws {
        let fixture = Fixture()
        defer { fixture.remove() }
        let first = fixture.manga("a"), second = fixture.manga("b", source: "second")
        fixture.read(first, chapter: "1", page: 2, of: 10)
        fixture.finish(second, chapter: "2")
        let winner = try #require(fixture.works.workId(for: ListingKey(first)))
        let loser = try #require(fixture.works.workId(for: ListingKey(second)))
        #expect(fixture.choose()?.entry.mangaId == "a", "precondition: separate Works both count")

        fixture.works.merge(loser, into: winner)
        #expect(fixture.choose() == nil, "chapter 1 on the other Listing is behind chapter 2")

        fixture.know(first, chapters: ["1", "2", "3", "4"])
        fixture.history.markRead(manga: first, chapter: Chapter(id: "a-3", number: "3", title: nil))
        let choice = try #require(fixture.choose())
        #expect(choice.entry.mangaId == "b")
        #expect(choice.step == .next(chapter: try #require(ChapterOrdinal.parse("4"))))
    }

    @Test("A title whose Source is gone is passed over")
    func missingSourceSkipped() {
        let fixture = Fixture()
        defer { fixture.remove() }
        // Installed once, not registered now. The registry sends an id it has never heard of
        // to the active Source instead.
        fixture.registry.setKnownSourceIDs(["uninstalled"])
        fixture.read(fixture.manga("here"), chapter: "1", page: 2, of: 10)
        fixture.read(fixture.manga("gone", source: "uninstalled"), chapter: "1", page: 2, of: 10)
        #expect(fixture.choose()?.entry.mangaId == "here")
    }

    @Test("The search stops after its limit of titles")
    func searchLimit() {
        let fixture = Fixture()
        defer { fixture.remove() }
        fixture.read(fixture.manga("old"), chapter: "1", page: 2, of: 10)
        for index in 1..<ContinueReading.searchLimit { fixture.finish(fixture.manga("m\(index)"), chapter: "1") }
        #expect(fixture.choose()?.entry.mangaId == "old", "the last title within the limit")

        fixture.finish(fixture.manga("one-more"), chapter: "1")
        #expect(fixture.choose() == nil)
    }

    @Test("No history offers nothing")
    func emptyHistory() {
        let fixture = Fixture()
        defer { fixture.remove() }
        #expect(fixture.choose() == nil)
    }
}

@MainActor
private final class Fixture {
    private let directory = TestDirectory("ContinueReadingTests")
    private let suite = TestDefaults("ContinueReadingTests")
    let works: WorkStore
    let library: LibraryStore
    let history: HistoryStore
    let updates: UpdateStateStore
    let registry: SourceRegistry

    init() {
        try? FileManager.default.createDirectory(at: directory.url, withIntermediateDirectories: true)
        registry = SourceRegistry(sources: [StubSource(id: "first"), StubSource(id: "second")],
                                  defaults: suite.defaults)
        works = WorkStore(directory: directory.url)
        library = LibraryStore(defaults: suite.defaults, works: works, registry: registry)
        history = HistoryStore(defaults: suite.defaults, works: works)
        updates = UpdateStateStore(directory: directory.url, works: works)
    }

    func remove() {
        suite.remove()
        directory.remove()
    }

    func choose() -> ContinueReading? {
        ContinueReading.choose(history: history, works: works, library: library,
                               updates: updates, registry: registry)
    }

    func manga(_ id: String, source: String = "first") -> Manga {
        Manga(id: id, sourceId: source, title: "Title \(id)", description: "", status: "ongoing",
              year: nil, coverURL: nil, malId: nil)
    }

    func read(_ manga: Manga, chapter: String, page: Int, of pageCount: Int) {
        history.record(manga: manga, chapter: Chapter(id: "\(manga.id)-\(chapter)", number: chapter, title: nil),
                       position: ReadingPosition(page: page), pageCount: pageCount)
    }

    func finish(_ manga: Manga, chapter: String) {
        read(manga, chapter: chapter, page: 9, of: 10)
    }

    func know(_ manga: Manga, chapters: [String]) {
        _ = updates.absorb(workId: works.mint(from: manga), listing: ListingKey(manga), rawNumbers: chapters)
    }
}

private struct StubSource: MangaSource {
    let id: String
    var name: String { id }
    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
    func mangaDetail(id: String) async throws -> MangaDetail { throw SourceError.unsupported("detail") }
    func chapters(mangaId: String) async throws -> [Chapter] { [] }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
}
