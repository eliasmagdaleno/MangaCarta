//
//  CoverChoiceTests.swift
//  EtokiTests
//
//  The reader's cover for a Work (ADR-0031): which image every screen tries first, when a
//  choice is set aside, and which covers are offered.
//

import SwiftUI
import XCTest
@testable import Etoki

@MainActor
final class CoverChoiceTests: XCTestCase {
    private var defaults: UserDefaults!
    private var works: WorkStore!
    private var registry: SourceRegistry!

    private let ownA = URL(string: "https://a.test/own.jpg")!
    private let ownB = URL(string: "https://b.test/own.jpg")!
    private let volume = URL(string: "https://a.test/volume-3.jpg")!

    override func setUp() async throws {
        defaults = makeTestDefaults("CoverChoiceTests")
        works = WorkStore(directory: makeTestDirectory("CoverChoiceTests"))
        registry = makeRegistry([CoverSource(id: "a"), CoverSource(id: "b", covers: nil)])
    }

    private func makeRegistry(_ sources: [CoverSource]) -> SourceRegistry {
        SourceRegistry(sources: sources, defaults: defaults)
    }

    private func makeStore() -> CoverChoiceStore {
        CoverChoiceStore(defaults: defaults, works: works, registry: registry)
    }

    private func manga(_ source: String, id: String = "one", cover: URL? = nil) -> Manga {
        Manga(id: id, sourceId: source, title: "Title \(id)", description: "", status: "ongoing",
              year: nil, coverURL: cover, malId: nil)
    }

    private func urls(_ store: CoverChoiceStore, _ manga: Manga) -> [URL] {
        store.candidates(for: ListingKey(manga), ownURL: manga.coverURL).map(\.url)
    }

    // MARK: - Resolution

    func testWithoutAChoiceEachListingShowsItsOwnCover() {
        let a = manga("a", cover: ownA)
        let store = makeStore()
        XCTAssertEqual(urls(store, a), [ownA])
        XCTAssertEqual(urls(store, manga("a")), [])
        XCTAssertEqual(store.candidates(for: nil, ownURL: ownA), [CoverCandidate(url: ownA, pagePolicy: nil)])
    }

    /// The choice belongs to the Work, survives a relaunch, and always loads under the policy
    /// of the Source it came from, never that of the Listing on screen.
    func testAChoiceShowsOnEveryListingUnderItsOwnSourcesPolicy() {
        let a = manga("a", cover: ownA), b = manga("b", cover: ownB)
        let work = works.mint(from: a)
        _ = works.addListing(b, to: work, recordExternalIds: false)
        makeStore().choose(volume, from: ListingKey(a), for: work)

        let store = makeStore()
        XCTAssertEqual(urls(store, a), [volume, ownA])
        let shown = store.candidates(for: ListingKey(b), ownURL: ownB)
        XCTAssertEqual(shown.map(\.url), [volume, ownB])
        XCTAssertEqual(shown.map { $0.pagePolicy?.sourceID.rawValue }, ["a", "b"])
        XCTAssertEqual(urls(store, manga("a", id: "other", cover: ownB)), [ownB], "another title is untouched")
    }

    func testChoosingTheListingsOwnCoverTriesItOnce() {
        let a = manga("a", cover: ownA)
        let work = works.mint(from: a)
        let store = makeStore()
        store.choose(ownA, from: ListingKey(a), for: work)
        XCTAssertEqual(urls(store, a), [ownA])
    }

    func testClearingGoesBackToTheOwnCover() {
        let a = manga("a", cover: ownA)
        let work = works.mint(from: a)
        let store = makeStore()
        store.choose(volume, from: ListingKey(a), for: work)
        store.clearChoice(for: work)
        XCTAssertEqual(urls(store, a), [ownA])
        XCTAssertEqual(urls(makeStore(), a), [ownA])
    }

    // MARK: - Set aside, not forgotten

    func testAChoiceWaitsWhileItsSourceIsGoneOrOffersNoCovers() {
        let a = manga("a", cover: ownA)
        let work = works.mint(from: a)
        makeStore().choose(volume, from: ListingKey(a), for: work)

        registry = makeRegistry([CoverSource(id: "b")])
        XCTAssertEqual(urls(makeStore(), a), [ownA], "removed")
        registry = makeRegistry([CoverSource(id: "a", covers: nil)])
        XCTAssertEqual(urls(makeStore(), a), [ownA], "no longer offers covers")
        registry = makeRegistry([CoverSource(id: "a")])
        XCTAssertEqual(urls(makeStore(), a), [volume, ownA], "back")
    }

    func testAChoiceIsSetAsideWhenItsListingLeavesTheWork() {
        let a = manga("a", cover: ownA), b = manga("b", cover: ownB)
        let work = works.mint(from: a)
        _ = works.addListing(b, to: work, recordExternalIds: false)
        let store = makeStore()
        store.choose(volume, from: ListingKey(a), for: work)
        _ = works.removeListing(ListingKey(a), from: work, keepingReadState: true)
        XCTAssertEqual(urls(store, b), [ownB])
    }

    // MARK: - Merges

    func testMergesCarryTheChoiceAndTheSurvivorsWins() {
        let a = manga("a", cover: ownA), other = manga("a", id: "two", cover: ownB)
        let survivor = works.mint(from: a), loser = works.mint(from: other)
        let store = makeStore()
        store.choose(volume, from: ListingKey(other), for: loser)
        XCTAssertTrue(works.merge(loser, into: survivor))
        XCTAssertEqual(urls(store, a), [volume, ownA])

        // A write re-keys, so clearing on the survivor clears the carried choice too.
        store.clearChoice(for: survivor)
        XCTAssertEqual(urls(makeStore(), a), [ownA])

        let third = works.mint(from: manga("a", id: "three"))
        store.choose(ownB, from: ListingKey(a), for: survivor)
        store.choose(volume, from: ListingKey(sourceId: "a", mangaId: "three"), for: third)
        XCTAssertTrue(works.merge(third, into: survivor))
        XCTAssertEqual(urls(makeStore(), a), [ownB, ownA])
    }

    // MARK: - What is offered

    func testOffersTheServingListingFirstThenTheWorksOthers() async {
        let two = [MangaCover(url: ownA), MangaCover(url: volume)]
        let a = ListingKey(sourceId: "a", mangaId: "one"), b = ListingKey(sourceId: "b", mangaId: "one")
        let cases: [([CoverSource], ListingKey?)] = [
            ([CoverSource(id: "a", covers: two), CoverSource(id: "b", covers: two)], a),
            ([CoverSource(id: "a", covers: nil), CoverSource(id: "b", covers: two)], b),
            ([CoverSource(id: "a", covers: [two[0]]), CoverSource(id: "b", covers: two)], b),
            ([CoverSource(id: "a", covers: two, fails: true), CoverSource(id: "b", covers: two)], b),
            ([CoverSource(id: "b", covers: two)], b),
            ([CoverSource(id: "a", covers: [two[0]]), CoverSource(id: "b", covers: [])], nil),
            ([CoverSource(id: "a", covers: two, fails: true)], nil)
        ]
        for (index, (sources, expected)) in cases.enumerated() {
            let model = CoverOptionsModel()
            await model.load(serving: a, others: [a, b], registry: makeRegistry(sources))
            XCTAssertEqual(model.listing, expected, "case \(index)")
            XCTAssertEqual(model.options.map(\.cover), expected == nil ? [] : two, "case \(index)")
        }
    }

    func testLabelsNameVolumeLanguageAndRepeats() {
        func labels(_ covers: [(String?, String?)]) -> [String] {
            CoverOption.options(from: covers.enumerated().map {
                MangaCover(url: URL(string: "https://a.test/\($0.offset)")!, volume: $0.element.0, language: $0.element.1)
            }, locale: Locale(identifier: "en_US")).map(\.label)
        }
        XCTAssertEqual(labels([("1", "ja"), ("2", "ja"), (nil, "ja")]), ["Volume 1", "Volume 2", "Cover 3"])
        XCTAssertEqual(labels([("1", "ja"), ("1", "fr"), ("1", "ja")]),
                       ["Volume 1, Japanese", "Volume 1, French", "Volume 1, Japanese (2)"])
    }

    // MARK: - The view

    /// A chosen cover that will not load falls back to the Listing's own (ADR-0031).
    func testAMissingChosenImageFallsBackToTheNextCandidate() async throws {
        let directory = makeTestDirectory("CoverChoiceImages")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let present = directory.appendingPathComponent("own.png")
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 6)).image { _ in }
        try XCTUnwrap(image.pngData()).write(to: present)
        let missing = directory.appendingPathComponent("gone.png")

        for (urls, loads) in [([missing, present], true), ([missing], false)] {
            let settled = expectation(description: "settled")
            settled.assertForOverFulfill = false
            var loaded = false
            let view = CachedAsyncImage(candidates: urls.map { CoverCandidate(url: $0, pagePolicy: nil) }) { phase in
                Color.clear.onChange(of: phase.image != nil || phase.error != nil, initial: true) { _, done in
                    guard done else { return }
                    loaded = phase.image != nil
                    settled.fulfill()
                }
            }.environment(\.imageCache, ImageCache(directory: directory.appendingPathComponent("cache")))
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
            window.rootViewController = UIHostingController(rootView: view)
            window.isHidden = false
            await fulfillment(of: [settled], timeout: 5)
            XCTAssertEqual(loaded, loads)
            window.isHidden = true
        }
    }
}

private struct CoverSource: MangaSource {
    let id: String
    /// Nil when the Source does not offer covers at all.
    var covers: [MangaCover]? = []
    var fails = false
    var name: String { id }
    var supportsCovers: Bool { covers != nil }
    var pageImagePolicy: PageImagePolicy? { PageImagePolicy(sourceID: QualifiedSourceID(rawValue: id), referer: nil) }

    func covers(mangaId: String) async throws -> [MangaCover] {
        if fails { throw URLError(.notConnectedToInternet) }
        return covers ?? []
    }
    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
    func mangaDetail(id: String) async throws -> MangaDetail {
        MangaDetail(description: "", authors: [], tags: [], contentRating: nil)
    }
    func chapters(mangaId: String) async throws -> [Chapter] { [] }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
}
