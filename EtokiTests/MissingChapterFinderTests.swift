//
//  MissingChapterFinderTests.swift
//  EtokiTests
//
//  Which Sources may be asked for a missing chapter, and that asking never costs the reader anything (ADR-0035).
//

import XCTest
@testable import Etoki

@MainActor
final class MissingChapterFinderTests: XCTestCase {
    private let usual = ListingKey(sourceId: "one", mangaId: "one-title")
    private let own = (1...20).filter { $0 != 17 }.map { Chapter(id: "one-\($0)", number: "\($0)", title: nil) }

    private struct Fixture {
        let finder: MissingChapterFinder
        let works: WorkStore
        let lists: ListingCountCache
        let fulfillment: FulfillmentCoordinator
        let work: WorkID
    }

    private final class Clock { var now = Date(timeIntervalSince1970: 1_000_000) }

    private func make(_ others: [FillSource], linked: Bool = true, showsAdult: @escaping () -> Bool = { true },
                      patience: TimeInterval = 5, clock: Clock = Clock()) -> Fixture {
        let directory = makeTestDirectory("MissingChapterFinder"), defaults = makeTestDefaults("MissingChapterFinder")
        let registry = SourceRegistry(sources: [FillSource(id: "one", chapters: own)] + others, defaults: defaults,
                                      showAdultContent: showsAdult)
        let works = WorkStore(directory: directory)
        let work = works.mint(from: manga("one"))
        if linked { for other in others { _ = works.linkListing(manga(other.id), to: work) } }
        let lists = ListingCountCache(directory: directory)
        let fulfillment = FulfillmentCoordinator(works: works, registry: registry, counts: lists,
                                                 preferences: SourcePreferenceStore(defaults: defaults, works: works))
        let downloads = DownloadCenter(files: DownloadFiles(root: directory.appendingPathComponent("Downloads")),
                                       registry: registry, imageCache: ImageCache(directory: directory.appendingPathComponent("cache")),
                                       defaults: defaults)
        return Fixture(finder: MissingChapterFinder(works: works, registry: registry, fulfillment: fulfillment, lists: lists,
                                                    downloads: downloads, patience: patience, now: { clock.now }),
                       works: works, lists: lists, fulfillment: fulfillment, work: work)
    }

    private func manga(_ source: String) -> Manga {
        Manga(id: "\(source)-title", sourceId: source, title: "Title", description: "", status: "", year: nil, coverURL: nil, malId: nil)
    }

    private func full(_ id: String, isNSFW: Bool = false, language: String? = "en") -> FillSource {
        FillSource(id: id, chapters: (1...20).map { Chapter(id: "\(id)-\($0)", number: "\($0)", title: nil) },
                   isNSFW: isNSFW, readingLanguage: language)
    }

    func testALinkedSourceFillsTheHole() async {
        let two = full("two"), fixture = make([two])
        let fills = await fixture.finder.find(for: usual, in: own)
        XCTAssertEqual(fills.chapters.map(\.id), [.init(listing: ListingKey(sourceId: "two", mangaId: "two-title"), chapterID: "two-17")])
        XCTAssertEqual(fills.chapters.first?.origin, "from TWO")
        XCTAssertEqual(two.asked, ["two-title"], "a Source is only ever asked about its own Listing")
    }

    func testNoHoleMeansNobodyIsAsked() async {
        let two = full("two"), fixture = make([two])
        let fills = await fixture.finder.find(for: usual, in: two.list)
        XCTAssertEqual(fills, ChapterFills())
        XCTAssertEqual(two.asked, [])
    }

    func testAnUnlinkedSourceIsNeverAsked() async {
        let two = full("two"), fixture = make([two], linked: false)
        let fills = await fixture.finder.find(for: usual, in: own)
        XCTAssertEqual(fills, ChapterFills())
        XCTAssertEqual(two.asked, [])
        XCTAssertFalse(fixture.finder.areLinked(usual, ListingKey(sourceId: "two", mangaId: "two-title")))
    }

    func testAHiddenAdultSourceIsNeitherAskedNorUsed() async {
        var shows = false
        let two = full("two", isNSFW: true), fixture = make([two], showsAdult: { shows })
        let hidden = await fixture.finder.find(for: usual, in: own)
        XCTAssertEqual(hidden, ChapterFills())
        XCTAssertEqual(two.asked, [])
        XCTAssertNil(fixture.finder.source(for: ListingKey(sourceId: "two", mangaId: "two-title")))

        shows = true
        let shown = await fixture.finder.find(for: usual, in: own)
        XCTAssertEqual(shown.chapters.map(\.chapter.id), ["two-17"])
        XCTAssertEqual(fixture.finder.source(for: ListingKey(sourceId: "two", mangaId: "two-title"))?.id, "two")

        shows = false
        let hiddenAgain = await fixture.finder.find(for: usual, in: own)
        XCTAssertEqual(hiddenAgain, ChapterFills(), "a list already in memory is hidden with its Source")
    }

    func testAnotherLanguageIsNotAsked() async {
        let spanish = full("two", language: "es"), unknown = full("three", language: nil), fixture = make([spanish, unknown])
        let fills = await fixture.finder.find(for: usual, in: own)
        XCTAssertEqual(fills, ChapterFills())
        XCTAssertEqual(spanish.asked + unknown.asked, [])
    }

    func testLanguagesMatchByTheirCommonPart() {
        XCTAssertTrue(SourceLanguageSetting.matches("es", "es-419"))
        XCTAssertTrue(SourceLanguageSetting.matches("en-US", "en"))
        XCTAssertFalse(SourceLanguageSetting.matches("pt-BR", "pt-PT"))
        XCTAssertFalse(SourceLanguageSetting.matches("fi", "fil"))
        XCTAssertFalse(SourceLanguageSetting.matches(nil, nil))
    }

    func testASlowSourceIsNotWaitedForAndItsLateAnswerIsKept() async {
        let slow = full("two"), fixture = make([slow], patience: 0.05)
        slow.isHeld = true
        let first = await fixture.finder.find(for: usual, in: own)
        XCTAssertEqual(first, ChapterFills())
        slow.isHeld = false
        for _ in 0..<500 where fixture.lists.chapters(for: ListingKey(sourceId: "two", mangaId: "two-title")) == nil {
            try? await Task.sleep(for: .milliseconds(5))
        }
        let second = await fixture.finder.find(for: usual, in: own)
        XCTAssertEqual(second.chapters.map(\.chapter.id), ["two-17"])
        XCTAssertEqual(slow.asked.count, 1)
    }

    func testAFailingSourceDoesNotStopAnotherAndIsLeftAloneForAWhile() async {
        let clock = Clock(), broken = full("two"), fixture = make([broken, full("three")], clock: clock)
        broken.fails = true
        let fills = await fixture.finder.find(for: usual, in: own)
        XCTAssertEqual(fills.chapters.map(\.chapter.id), ["three-17"])
        _ = await fixture.finder.find(for: usual, in: own)
        XCTAssertEqual(broken.asked.count, 1)
        clock.now += MissingChapterFinder.retryAfter
        _ = await fixture.finder.find(for: usual, in: own)
        XCTAssertEqual(broken.asked.count, 2)
    }

    func testCountingSourcesKeepsTheirListsSoNobodyIsAskedTwice() async {
        let two = full("two"), fixture = make([two])
        await fixture.fulfillment.reconcile(fixture.work)
        let fills = await fixture.finder.find(for: usual, in: own)
        XCTAssertEqual(fills.chapters.map(\.chapter.id), ["two-17"])
        XCTAssertEqual(two.asked.count, 1)
        XCTAssertEqual(fixture.finder.wholeList(of: ListingKey(sourceId: "two", mangaId: "two-title")).count, 20)
    }

    func testAListingTheReaderRemovedIsNotUsedFromMemory() async {
        let fixture = make([full("two")])
        _ = await fixture.finder.find(for: usual, in: own)
        _ = fixture.works.removeListing(ListingKey(sourceId: "two", mangaId: "two-title"), from: fixture.work, keepingReadState: true)
        let fills = await fixture.finder.find(for: usual, in: own)
        XCTAssertEqual(fills, ChapterFills())
    }

    func testChangingASourcesLanguageForgetsItsList() async {
        let two = full("two"), fixture = make([two])
        _ = await fixture.finder.find(for: usual, in: own)
        fixture.lists.invalidate(sourceId: "two")
        XCTAssertNil(fixture.lists.chapters(for: ListingKey(sourceId: "two", mangaId: "two-title")))
    }
}

final class FillSource: MangaSource, @unchecked Sendable {
    let id: String
    var name: String { id.uppercased() }
    let isNSFW: Bool
    let readingLanguage: String?
    let list: [Chapter]
    var isHeld = false
    var fails = false
    private(set) var asked: [String] = []

    init(id: String, chapters: [Chapter], isNSFW: Bool = false, readingLanguage: String? = "en") {
        self.id = id
        list = chapters
        self.isNSFW = isNSFW
        self.readingLanguage = readingLanguage
    }

    @MainActor func chapters(mangaId: String) async throws -> [Chapter] {
        asked.append(mangaId)
        while isHeld { try await Task.sleep(for: .milliseconds(2)) }
        if fails { throw URLError(.badServerResponse) }
        return list
    }
    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
    func mangaDetail(id: String) async throws -> MangaDetail { MangaDetail(description: "", authors: [], tags: [], contentRating: nil) }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
}
