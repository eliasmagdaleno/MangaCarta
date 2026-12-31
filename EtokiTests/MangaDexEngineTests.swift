//
//  MangaDexEngineTests.swift
//  EtokiTests
//
//  The MangaDex extension engine (no-built-in-Sources slice 5), run exactly as an
//  installed Source runs: `ExtensionSource` → `ExtensionRuntime` → `host.http` →
//  `HostHTTPClient`. Only the transport is fake, and it serves captured MangaDex JSON,
//  so URL policy, redirects, rate limiting and result validation are all the real ones.
//
//  The engine and index under `__Fixtures__/mangadex/` are the copies published to the
//  engines repository; `testIndexPinsThisEngine` keeps the two from drifting.
//

import CryptoKit
import XCTest
@testable import Etoki

enum MangaDexFixtures {
    static var directory: URL { FixtureSite.root.appendingPathComponent("mangadex") }

    static let script: String = {
        let url = directory.appendingPathComponent("engine.js")
        guard let data = try? Data(contentsOf: url) else { preconditionFailure("missing \(url.path)") }
        guard let script = String(bytes: data, encoding: .utf8) else {
            preconditionFailure("non-UTF-8 engine.js")
        }
        return script
    }()

    static let index: [String: Any] = {
        let url = directory.appendingPathComponent("index.json")
        guard let data = try? Data(contentsOf: url),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            preconditionFailure("missing or malformed \(url.path)")
        }
        return root
    }()

    static var bundle: [String: Any] {
        ((index["bundles"] as? [[String: Any]])?.first)!
    }

    static let declarationJSON: String = {
        let source = ((bundle["sources"] as? [[String: Any]])?.first)!
        let data: Data
        do {
            data = try JSONSerialization.data(withJSONObject: source)
        } catch {
            preconditionFailure("malformed MangaDex declaration: \(error)")
        }
        guard let declaration = String(bytes: data, encoding: .utf8) else {
            preconditionFailure("non-UTF-8 declaration")
        }
        return declaration
    }()

    static func body(_ file: String) throws -> Data {
        try Data(contentsOf: directory.appendingPathComponent("api").appendingPathComponent(file))
    }

    static let mangaID = "0a580438-bc72-4503-940b-12a5da881b56"
    static let malID = 172247
    static let chapterID = "93ea0d72-169d-4418-b48d-95091972a871"
    static let api = "https://api.mangadex.org"
}

/// Serves captured MangaDex JSON by canonical URL (query order normalized). An unrouted
/// URL is a test bug, so it answers 599 with the URL in the body rather than guessing.
actor MangaDexFixtureTransport: HostHTTPTransport {
    private struct Route { let status: Int; let headers: [String: String]; let file: String? }
    private var routes: [String: Route] = [:]
    private var urls: [String] = []

    func route(_ url: String, to file: String) {
        route(url, status: 200, headers: ["Content-Type": "application/json"], file: file)
    }

    func route(_ url: String, status: Int, headers: [String: String], file: String?) {
        routes[FixtureSite.canonical(url)] = Route(status: status, headers: headers, file: file)
    }

    func requestedURLs() -> [String] { urls }

    func send(_ request: URLRequest) async throws -> HostHTTPTransportResponse {
        let url = request.url!
        let key = FixtureSite.canonical(url.absoluteString)
        urls.append(key)
        guard let route = routes[key] else {
            return HostHTTPTransportResponse(statusCode: 599, url: url, headers: [:],
                                             body: Data("unrouted \(key)".utf8),
                                             connectedPeerAddress: "93.184.216.34")
        }
        let body = try route.file.map(MangaDexFixtures.body) ?? Data()
        return HostHTTPTransportResponse(statusCode: route.status, url: url,
                                         headers: route.headers, body: body,
                                         connectedPeerAddress: "93.184.216.34")
    }
}

private struct PublicResolver: HostNameResolving {
    func addresses(for host: String) async throws -> [String] { ["93.184.216.34"] }
}

/// The production factory's `host.http`, minus the network: real policy, real client.
final class MangaDexFixtureHost: ExtensionSourceHosting {
    let transport = MangaDexFixtureTransport()

    func capabilities(for declaration: SourceDeclaration,
                      operation: SourceOperation,
                      invocationID: UUID) -> [ExtensionHostCapability] {
        let client = HostHTTPClient(sourceID: declaration.qualifiedId,
                                    allowedOrigins: declaration.network.httpOrigins,
                                    transport: transport,
                                    resolver: PublicResolver())
        return [HostHTTPJSCapability(client: client)]
    }
}

@MainActor
final class MangaDexEngineTests: XCTestCase {

    private static let qualifiedID = "6f1d9c2e-4b7a-4c1e-9e3d-2a8b5c7d1f00:mangadex"

    private var lifecycle: SourceLifecycleRegistry!
    private var host: MangaDexFixtureHost!

    override func setUp() {
        super.setUp()
        lifecycle = SourceLifecycleRegistry()
        host = MangaDexFixtureHost()
    }

    private func declaration() throws -> SourceDeclaration {
        try PortFixtures.declaration(MangaDexFixtures.declarationJSON, qualifiedId: Self.qualifiedID)
    }

    private func makeSource(language: String? = nil) throws -> ExtensionSource {
        let declaration = try declaration()
        try lifecycle.register(declaration)
        return ExtensionSource(declaration: declaration,
                               script: MangaDexFixtures.script,
                               isNSFW: false,
                               lifecycle: lifecycle,
                               host: host,
                               // These tests check the engine's mapping, not the adult filter,
                               // so they must not depend on the device's setting.
                               showAdultContent: { true },
                               storedLanguage: { language })
    }

    /// Host API 1.8 is the floor because `covers` needs it. The reports, which needed 1.3, stay:
    /// MangaDex@Home asks
    /// readers to report every page load from its network to `api.mangadex.network`.
    func testTheDeclarationValidatesUnderHostAPI18WithImageLoadReports() throws {
        let declaration = try declaration()
        XCTAssertEqual(declaration.network.httpOrigins,
                       ["https://api.mangadex.org", "https://api.mangadex.network"])
        XCTAssertEqual(declaration.network.assetOrigins,
                       ["https://uploads.mangadex.org", "https://*.mangadex.network"])
        XCTAssertEqual(declaration.network.browserOrigins, ["https://mangadex.org"])
        XCTAssertEqual(declaration.network.imageLoadReports,
                       ImageLoadReportPolicy(endpoint: URL(string: "https://api.mangadex.network/report")!,
                                             origins: ["https://*.mangadex.network"]))
        // The host selects its highest supported minor; 1.8 is the floor this engine needs.
        XCTAssertGreaterThanOrEqual(declaration.selectedHostAPIVersion, HostAPIVersion(major: 1, minor: 8))
        XCTAssertEqual(declaration.languages.mode, .selectable)
        XCTAssertEqual(declaration.languages.tags.first, "en")
    }

    func testSearchMapsListingsWithCoverMalIdAndQualifiedSourceId() async throws {
        await host.transport.route(
            "\(MangaDexFixtures.api)/manga?title=Yotsuba&availableTranslatedLanguage[]=en&includes[]=cover_art&limit=5&offset=0",
            to: "search-yotsuba.json")
        let source = try makeSource()

        let results = try await source.search(title: "Yotsuba", limit: 5, offset: 0)

        let manga = try XCTUnwrap(results.first { $0.id == MangaDexFixtures.mangaID })
        XCTAssertEqual(manga.sourceId, Self.qualifiedID)
        XCTAssertEqual(manga.malId, MangaDexFixtures.malID)
        let cover = try XCTUnwrap(manga.coverURL?.absoluteString)
        XCTAssertTrue(cover.hasPrefix("https://uploads.mangadex.org/covers/\(MangaDexFixtures.mangaID)/"))
        XCTAssertTrue(cover.hasSuffix(".512.jpg"))
        XCTAssertFalse(manga.title.isEmpty)
    }

    func testPopularAndNewTitlesUseTheCompiledSourcesOrdering() async throws {
        await host.transport.route(
            "\(MangaDexFixtures.api)/manga?order[rating]=desc&availableTranslatedLanguage[]=en&includes[]=cover_art&limit=5&offset=0",
            to: "popular.json")
        await host.transport.route(
            "\(MangaDexFixtures.api)/manga?order[createdAt]=desc&availableTranslatedLanguage[]=en&includes[]=cover_art&limit=5&offset=0",
            to: "new-titles.json")
        let source = try makeSource()

        let popular = try await source.popular(limit: 5, offset: 0)
        let newTitles = try await source.newTitles(limit: 5, offset: 0)

        XCTAssertEqual(popular.count, 5)
        XCTAssertEqual(newTitles.count, 5)
    }

    // Review Focus 4
    func testNoEnglishTitleFallsBackAndASlugMalIdIsDroppedNotFatal() async throws {
        await host.transport.route(
            "\(MangaDexFixtures.api)/manga?title=Yotsuba&availableTranslatedLanguage[]=en&includes[]=cover_art&limit=5&offset=0",
            to: "manga-no-english.json")
        let source = try makeSource()

        let results = try await source.search(title: "Yotsuba", limit: 5, offset: 0)

        XCTAssertEqual(results.map(\.title), ["Yotsuba to!"])
        XCTAssertNil(results.first?.malId)
    }

    // Review Focus 3
    func testA429SurfacesAsRateLimited() async throws {
        await host.transport.route(
            "\(MangaDexFixtures.api)/manga?title=Yotsuba&availableTranslatedLanguage[]=en&includes[]=cover_art&limit=5&offset=0",
            status: 429, headers: ["Retry-After": "7"], file: nil)
        let source = try makeSource()

        do {
            _ = try await source.search(title: "Yotsuba", limit: 5, offset: 0)
            XCTFail("expected rate_limited")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .rateLimited(retryAfterSeconds: 7))
            XCTAssertEqual(error.errorDescription,
                           "The site is asking for a pause. Try again in about 7 seconds.")
        }
    }

    // Review Focus 5
    func testLatestUpdatesDedupesToOneUpdatePerMangaInNewestChapterOrder() async throws {
        let api = MangaDexFixtures.api
        await host.transport.route(
            "\(api)/chapter?includes[]=manga&translatedLanguage[]=en&order[readableAt]=desc&limit=40&offset=0",
            to: "latest-chapters-dupes.json")
        await host.transport.route(
            "\(api)/manga?includes[]=cover_art&ids[]=m-a&ids[]=m-b&limit=2",
            to: "latest-manga-shuffled.json")
        let source = try makeSource()

        let updates = try await source.latestUpdates(limitTitles: 20, offset: 0)

        XCTAssertEqual(updates.map(\.manga.id), ["m-a", "m-b"])
        XCTAssertEqual(updates.map(\.chapterId), ["c-1", "c-3"])
    }

    func testLatestUpdatesCursorKeepsUnreturnedTitlesForTheNextPage() async throws {
        let api = MangaDexFixtures.api
        let chapterQuery = "\(api)/chapter?includes[]=manga&translatedLanguage[]=en&order[readableAt]=desc&limit=2"
        await host.transport.route("\(chapterQuery)&offset=0", to: "latest-chapters-distinct-p0.json")
        await host.transport.route("\(chapterQuery)&offset=1", to: "latest-chapters-distinct-p1.json")
        await host.transport.route("\(api)/manga?includes[]=cover_art&ids[]=m-a&limit=1", to: "latest-manga-a.json")
        await host.transport.route("\(api)/manga?includes[]=cover_art&ids[]=m-b&limit=1", to: "latest-manga-b.json")
        let source = try makeSource()

        let first = try await source.latestUpdates(limitTitles: 1, offset: 0)
        let second = try await source.latestUpdates(limitTitles: 1, offset: 1)

        XCTAssertEqual(first.map(\.manga.id), ["m-a"])
        XCTAssertEqual(second.map(\.manga.id), ["m-b"])
    }

    func testTagBrowseResolvesTheTagNameToItsId() async throws {
        let romanceTagId = "423e2eae-a7a2-4a8b-ac03-a8351462d71d"
        await host.transport.route("\(MangaDexFixtures.api)/manga/tag", to: "tags.json")
        await host.transport.route(
            "\(MangaDexFixtures.api)/manga?includedTags[]=\(romanceTagId)&order[rating]=desc&" +
                "availableTranslatedLanguage[]=en&includes[]=cover_art&limit=5&offset=0",
            to: "tag-romance.json")
        let source = try makeSource()

        let results = try await source.mangaByTag(tag: "Romance", limit: 5, offset: 0)

        XCTAssertEqual(results.count, 5)
    }

    func testTagBrowseForAnUnknownTagIsAnEmptyFeedNotAnError() async throws {
        await host.transport.route("\(MangaDexFixtures.api)/manga/tag", to: "tags.json")
        let source = try makeSource()

        let results = try await source.mangaByTag(tag: "No Such Tag", limit: 5, offset: 0)

        XCTAssertTrue(results.isEmpty)
    }

    func testChaptersPageThroughEveryPageCreditGroupsAndCollapseDuplicateNumbers() async throws {
        let api = MangaDexFixtures.api
        for (offset, file) in [(0, "chapters-p0.json"), (100, "chapters-p1.json")] {
        let path = "\(api)/chapter?manga=m-1&translatedLanguage[]=en"
            await host.transport.route(
                "\(path)&order[chapter]=asc&includes[]=scanlation_group&limit=100&offset=\(offset)",
                to: file)
        }
        let source = try makeSource()

        let chapters = try await source.chapters(mangaId: "m-1")

        XCTAssertEqual(chapters.count, 101)                     // 102 minus the duplicate "1"
        XCTAssertEqual(chapters.first?.id, "ch-001")            // first upload of "1" wins
        XCTAssertEqual(chapters.first?.groups, ["Group A", "Group B"])
        XCTAssertFalse(chapters.contains { $0.id == "ch-002" })
        XCTAssertEqual(chapters.last?.number, "?")              // unknown numbers are never merged
        XCTAssertNotNil(chapters.first?.date)
    }

    func testDetailCarriesAuthorsTagsAndRating() async throws {
        await host.transport.route(
            "\(MangaDexFixtures.api)/manga/\(MangaDexFixtures.mangaID)?includes[]=author&includes[]=artist",
            to: "detail.json")
        let source = try makeSource()

        let detail = try await source.mangaDetail(id: MangaDexFixtures.mangaID)

        XCTAssertFalse(detail.authors.isEmpty)
        XCTAssertEqual(Set(detail.authors).count, detail.authors.count)   // author == artist listed once
        XCTAssertFalse(detail.tags.isEmpty)
        XCTAssertNotNil(detail.contentRating)
        XCTAssertEqual(detail.status, "ongoing")
        XCTAssertEqual(detail.year, 2024)
    }

    func testListingRefetchesOneMangaAndMissingIsNil() async throws {
        let api = MangaDexFixtures.api
        await host.transport.route("\(api)/manga/\(MangaDexFixtures.mangaID)?includes[]=cover_art",
                                   to: "listing.json")
        await host.transport.route("\(api)/manga/gone?includes[]=cover_art",
                                   status: 404, headers: [:], file: nil)
        let source = try makeSource()

        let found = try await source.manga(id: MangaDexFixtures.mangaID)
        let missing = try await source.manga(id: "gone")

        XCTAssertEqual(found?.malId, MangaDexFixtures.malID)
        XCTAssertNil(missing)
    }

    /// Every page is read, and the title's current cover is one of the choices, by the same URL.
    func testCoversReadEveryPageAndNameVolumeAndLanguage() async throws {
        let api = MangaDexFixtures.api
        let id = MangaDexFixtures.mangaID
        for (offset, file) in [(0, "covers-p0.json"), (100, "covers-p1.json")] {
            await host.transport.route("\(api)/cover?manga[]=\(id)&order[volume]=asc&limit=100&offset=\(offset)", to: file)
        }
        await host.transport.route("\(api)/manga/\(id)?includes[]=cover_art", to: "listing.json")
        let source = try makeSource()
        XCTAssertTrue(source.supportsCovers)

        let covers = try await source.covers(mangaId: id)
        let listing = try await source.manga(id: id)

        XCTAssertEqual(covers.count, 24)
        XCTAssertEqual(covers.first, MangaCover(
            url: URL(string: "https://uploads.mangadex.org/covers/\(id)/78993746-5f18-4775-852a-d3b82edb2ca9.png.512.jpg")!,
            volume: "1", language: "pt-BR"))
        XCTAssertEqual(covers.last?.volume, "12")
        XCTAssertTrue(covers.contains { $0.url == listing?.coverURL })
    }

    func testWebURLPointsAtTheTitlePage() async throws {
        let source = try makeSource()

        let url = try await source.webURL(forManga: MangaDexFixtures.mangaID)

        XCTAssertEqual(url?.absoluteString, "https://mangadex.org/title/\(MangaDexFixtures.mangaID)")
    }

    func testPagesHonourQualityAndPassTheWildcardAssetOrigin() async throws {
        let url = "\(MangaDexFixtures.api)/at-home/server/\(MangaDexFixtures.chapterID)"
        await host.transport.route(url, to: "at-home.json")
        let source = try makeSource()

        let saver = try await source.pageURLs(chapterId: MangaDexFixtures.chapterID, preferDataSaver: true)
        let original = try await source.pageURLs(chapterId: MangaDexFixtures.chapterID, preferDataSaver: false)

        XCTAssertFalse(saver.isEmpty)
        XCTAssertTrue(saver.allSatisfy { $0.path.contains("/data-saver/") })
        XCTAssertTrue(original.allSatisfy { $0.path.contains("/data/") })
        XCTAssertEqual(saver.count, original.count)
    }

    // Review Focus 1
    func testAnUndeclaredImageHostRejectsTheWholeChapter() async throws {
        await host.transport.route(
            "\(MangaDexFixtures.api)/at-home/server/\(MangaDexFixtures.chapterID)",
            to: "at-home-foreign.json")
        let source = try makeSource()

        do {
            _ = try await source.pageURLs(chapterId: MangaDexFixtures.chapterID, preferDataSaver: true)
            XCTFail("a page outside assetOrigins must reject the chapter")
        } catch let error as ExtensionSourceError {
            // The asset-origin validator (ExtensionDomainValidator.validatePages, via `invalid(...)`)
            // rejects with the default schema-error code, .invalidResponse — not .unsupported
            // (which is what an unrouted/unimplemented operation would surface as).
            XCTAssertEqual(error, .invocation(.invalidResponse))
        }
    }

    // #315: the engine names the status, so a chapter MangaDex doesn't have is permanent
    // (no Retry) while an outage stays transient.
    func testAMissingChapterIsAPermanentHTTPFailure() async throws {
        await host.transport.route(
            "\(MangaDexFixtures.api)/at-home/server/\(MangaDexFixtures.chapterID)",
            status: 404, headers: [:], file: nil)
        let source = try makeSource()

        do {
            _ = try await source.pageURLs(chapterId: MangaDexFixtures.chapterID, preferDataSaver: true)
            XCTFail("a 404 chapter must fail")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .http(status: 404))
            XCTAssertFalse(isTransientFailure(error))
        }
    }

    func testAnOutageIsATransientHTTPFailure() async throws {
        await host.transport.route(
            "\(MangaDexFixtures.api)/at-home/server/\(MangaDexFixtures.chapterID)",
            status: 503, headers: [:], file: nil)
        let source = try makeSource()

        do {
            _ = try await source.pageURLs(chapterId: MangaDexFixtures.chapterID, preferDataSaver: true)
            XCTFail("a 503 must fail")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .http(status: 503))
            XCTAssertTrue(isTransientFailure(error))
        }
    }

    func testIndexPinsThisEngine() throws {
        let data = try Data(contentsOf: MangaDexFixtures.directory.appendingPathComponent("engine.js"))
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(MangaDexFixtures.bundle["scriptSHA256"] as? String, digest)
    }

    func testSelectedSpanish419FiltersDiscoveryAndChapterRequestsWithoutFilteringBatchLookup() async throws {
        let api = MangaDexFixtures.api
        await host.transport.route(
            "\(api)/chapter?includes[]=manga&translatedLanguage[]=es-la&order[readableAt]=desc&limit=40&offset=0",
            to: "latest-chapters-dupes.json")
        await host.transport.route(
            "\(api)/manga?includes[]=cover_art&ids[]=m-a&ids[]=m-b&limit=2",
            to: "latest-manga-shuffled.json")
        await host.transport.route(
            "\(api)/chapter?manga=m-1&translatedLanguage[]=es-la&order[chapter]=asc&includes[]=scanlation_group&limit=100&offset=0",
            to: "chapters-p0.json")
        await host.transport.route(
            "\(api)/chapter?manga=m-1&translatedLanguage[]=es-la&order[chapter]=asc&includes[]=scanlation_group&limit=100&offset=100",
            to: "chapters-p1.json")
        await host.transport.route(
            "\(api)/manga?title=Yotsuba&availableTranslatedLanguage[]=es-la&includes[]=cover_art&limit=5&offset=0",
            to: "search-yotsuba.json")
        await host.transport.route(
            "\(api)/manga?order[rating]=desc&availableTranslatedLanguage[]=es-la&includes[]=cover_art&limit=5&offset=0",
            to: "popular.json")
        await host.transport.route(
            "\(api)/manga?order[createdAt]=desc&availableTranslatedLanguage[]=es-la&includes[]=cover_art&limit=5&offset=0",
            to: "new-titles.json")
        await host.transport.route("\(api)/manga/tag", to: "tags.json")
        let romance = "423e2eae-a7a2-4a8b-ac03-a8351462d71d"
        await host.transport.route(
            "\(api)/manga?includedTags[]=\(romance)&order[rating]=desc&" +
                "availableTranslatedLanguage[]=es-la&includes[]=cover_art&limit=5&offset=0",
            to: "tag-romance.json")
        let source = try makeSource(language: "es-419")

        _ = try await source.chapters(mangaId: "m-1")
        _ = try await source.latestUpdates(limitTitles: 20, offset: 0)
        _ = try await source.popular(limit: 5, offset: 0)
        _ = try await source.newTitles(limit: 5, offset: 0)
        _ = try await source.search(title: "Yotsuba", limit: 5, offset: 0)
        _ = try await source.mangaByTag(tag: "Romance", limit: 5, offset: 0)

        let urls = await host.transport.requestedURLs()
        XCTAssertEqual(urls.filter { $0.contains("translatedLanguage%5B%5D=es-la") }.count, 3)
        XCTAssertEqual(urls.filter { $0.contains("availableTranslatedLanguage%5B%5D=es-la") }.count, 4)
        let batchLookup = try XCTUnwrap(urls.first { $0.contains("ids%5B%5D=m-a") })
        XCTAssertFalse(batchLookup.contains("availableTranslatedLanguage"))
    }

    func testSelectedBrazilianPortugueseUsesLowercaseMangaDexCode() async throws {
        await host.transport.route(
            "\(MangaDexFixtures.api)/chapter?manga=m-1&translatedLanguage[]=pt-br&" +
                "order[chapter]=asc&includes[]=scanlation_group&limit=100&offset=0",
            to: "chapters-p0.json")
        await host.transport.route(
            "\(MangaDexFixtures.api)/chapter?manga=m-1&translatedLanguage[]=pt-br&" +
                "order[chapter]=asc&includes[]=scanlation_group&limit=100&offset=100",
            to: "chapters-p1.json")
        let source = try makeSource(language: "pt-BR")

        _ = try await source.chapters(mangaId: "m-1")

        let urls = await host.transport.requestedURLs()
        XCTAssertTrue(urls.contains { $0.contains("translatedLanguage%5B%5D=pt-br") })
    }

    func testUnselectedLanguageDefaultsToFirstDeclarationForDiscoveryAndChapters() async throws {
        await host.transport.route(
            "\(MangaDexFixtures.api)/manga?order[rating]=desc&availableTranslatedLanguage[]=en&includes[]=cover_art&limit=5&offset=0",
            to: "popular.json")
        await host.transport.route(
            "\(MangaDexFixtures.api)/chapter?manga=m-1&translatedLanguage[]=en&" +
                "order[chapter]=asc&includes[]=scanlation_group&limit=100&offset=0",
            to: "chapters-p0.json")
        await host.transport.route(
            "\(MangaDexFixtures.api)/chapter?manga=m-1&translatedLanguage[]=en&" +
                "order[chapter]=asc&includes[]=scanlation_group&limit=100&offset=100",
            to: "chapters-p1.json")
        let source = try makeSource()

        _ = try await source.popular(limit: 5, offset: 0)
        _ = try await source.chapters(mangaId: "m-1")

        let urls = await host.transport.requestedURLs()
        XCTAssertTrue(urls.contains { $0.contains("availableTranslatedLanguage%5B%5D=en") })
        XCTAssertTrue(urls.contains { $0.contains("translatedLanguage%5B%5D=en") })
    }
}
