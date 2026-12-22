import Foundation
import Testing
@testable import Etoki

enum ServerTestFeed {
    static func data(_ numbers: [String], next: String? = nil) -> Data {
        let nextLink = next.map { "<link rel=\"next\" href=\"\($0)\"/>" } ?? ""
        let books = numbers.map {
            "<entry><title>Chapter \($0)</title><link rel=\"http://vaemendis.net/opds-pse/stream\" href=\"/pages/\($0)/{pageNumber}\" pse:count=\"2\"/></entry>"
        }.joined()
        return Data("<feed xmlns=\"http://www.w3.org/2005/Atom\" xmlns:pse=\"http://vaemendis.net/opds-pse/ns\"><title>Series</title>\(nextLink)\(books)</feed>".utf8)
    }

    static func source(transport: ServerFixtureTransport) -> ServerSource {
        let record = ServerRecord(name: "Private server", catalogURL: URL(string: "https://private.local/opds")!)
        return ServerSource(record: record, catalog: ServerCatalog(search: nil, searchBaseURL: nil, newTitlesURL: nil),
            transport: transport, redactedHref: {
                try ServerRequestPolicy.redactedHref($0, record: record, pathKey: nil)
            }, contentPolicy: .opdsEvidenceOnly)
    }

    static func manga(_ source: ServerSource) -> Manga {
        Manga(id: "\(source.record.id.uuidString.lowercased())|/series", sourceId: source.id,
              title: "Private title", description: "", status: "ongoing", year: nil, coverURL: nil, malId: nil)
    }
}

@Suite struct ServerSourceTests {
    private func source(_ replies: [String: Data] = [:], search: ServerOpenSearch? = nil,
                        latest: URL? = nil) -> ServerSource {
        let record = ServerRecord(id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
                                  name: "Test", catalogURL: URL(string: "https://server.local/opds")!)
        return ServerSource(record: record, catalog: ServerCatalog(search: search,
            searchBaseURL: record.catalogURL, newTitlesURL: latest), transport: ServerFixtureTransport(replies),
            redactedHref: { try ServerRequestPolicy.redactedHref($0, record: record, pathKey: "TESTKEY0000") },
            contentPolicy: .opdsEvidenceOnly, showAdultContent: { false })
    }

    @Test func pageURLsSurviveAddressChange() async throws {
        let source = source()
        let pages = try await source.pageURLs(chapterId: "3|/pages/{pageNumber}?key={key}&updateProgress=true", preferDataSaver: false)
        #expect(pages.map(\.path) == ["/pages/0", "/pages/1", "/pages/2"])
        #expect(pages.allSatisfy { $0.host == "server.local" && $0.query?.contains("updateProgress=false") == true })
        #expect(pages.allSatisfy { $0.absoluteString.contains("%7Bkey%7D") })
        await #expect(throws: ServerError.unsupportedOriginalQuality) {
            try await source.pageURLs(chapterId: "1|/pages/{pageNumber}?width={maxWidth}", preferDataSaver: false)
        }
        #expect(try await source.pageURLs(chapterId: "1|/pages/{pageNumber}?width={maxWidth}", preferDataSaver: true).first?.query == "width=1600")
        for id in ["100001|/pages/{pageNumber}", "2|/pages/no-placeholder", "2|//evil/pages/{pageNumber}"] {
            await #expect(throws: ServerError.self) { try await source.pageURLs(chapterId: id, preferDataSaver: false) }
        }
    }

    @Test func noSearchDispatchesThroughExistential() async throws {
        let source: any MangaSource = source()
        #expect(!source.supportsSearch)
        #expect(!source.participatesInExternalMatching)
        #expect(source.participatesInUpdates)
        do { _ = try await source.search(title: "anything", limit: 10, offset: 0); Issue.record("Expected unsupported") }
        catch SourceError.unsupported(let name) { #expect(name == "search") }
    }

    @Test func chapterNumbersReserveRealDecimals() {
        #expect(ServerSource.chapterNumbers(["Ch. 1", "Ch. 1", "Ch. 1.1"]) == ["1", "1.2", "1.1"])
        #expect(ServerSource.chapterNumbers(["Saga 2024 Chapter 2.5", "Untitled", "Volume 4"]) == ["2.5", "2", "4"])
    }

    @Test func unstreamableSeriesThrowsAndMixedSeriesCountsSkippedBooks() async throws {
        let source = source(["/series": try OPDSFixture.data("komga/series.xml")])
        // Fixture URLs belong to the captured origin, so use a matching record for this test.
        let record = ServerRecord(name: "Komga", catalogURL: URL(string: "http://127.0.0.1:25600/opds/v1.2")!, allowsCleartext: true)
        let adapter = ServerSource(record: record, catalog: source.catalog,
            transport: ServerFixtureTransport(["/series": try OPDSFixture.data("komga/series.xml")]),
            redactedHref: { try ServerRequestPolicy.redactedHref($0, record: record, pathKey: nil) }, contentPolicy: .opdsEvidenceOnly)
        let id = ServerMangaID(serverID: record.id, href: "/series", serverOrigin: record.catalogURL, pathKey: nil)!
        let result = try await adapter.loadChapters(mangaId: id.rawValue)
        #expect(result.chapters.map(\.number) == ["1", "2"])
        #expect(result.skippedBooks == 1)
    }
}


extension ServerSourceTests {
    private func feed(_ entries: String, next: String? = nil) -> Data {
        let link = next.map { "<link rel=\"next\" href=\"\($0)\"/>" } ?? ""
        return Data("<feed xmlns=\"http://www.w3.org/2005/Atom\" xmlns:pse=\"http://vaemendis.net/opds-pse/ns\"><title>Series</title>\(link)\(entries)</feed>".utf8)
    }
    private func book(_ id: Int, title: String? = nil) -> String {
        "<entry><title>\(title ?? "Chapter \(id)")</title><link rel=\"http://vaemendis.net/opds-pse/stream\" href=\"/pages/\(id)/{pageNumber}\" pse:count=\"2\"/></entry>"
    }
    private var mangaID: String { "11111111-1111-1111-1111-111111111111|/series" }

    @Test func chaptersPaginateAndNumber() async throws {
        let first = feed(book(1, title: "Saga 2024 Chapter 1") + book(2, title: "Ch. 1"), next: "/second")
        let second = feed(book(1) + book(3, title: "Ch. 1.1"))
        let chapters = try await source(["/series": first, "/second": second]).chapters(mangaId: mangaID)
        #expect(chapters.map(\.number) == ["1", "1.2", "1.1"])
        #expect(Set(chapters.map(\.id)).count == 3)

        let recordedFirst = try OPDSFixture.feed("suwayomi/series-page-1.xml")
        let recordedSecond = try OPDSFixture.feed("suwayomi/series-page-2.xml")
        let next = try #require(recordedFirst.link(rel: "next")?.href)
        var replies = ["/series": try OPDSFixture.data("suwayomi/series-page-1.xml"),
                       next: try OPDSFixture.data("suwayomi/series-page-2.xml")]
        // Only one book-detail recording exists. Supply synthetic per-book streams at
        // the twelve recorded detail routes without changing either captured listing.
        for (index, entry) in (recordedFirst.entries + recordedSecond.entries).enumerated() {
            let href = try #require(entry.detailHref)
            let path = try #require(URL(string: href)?.path)
            replies[path] = feed(book(index + 1))
        }
        let recorded = try await source(replies).chapters(mangaId: mangaID)
        #expect(recorded.count == 12)
        #expect(Set(recorded.map(\.id)).count == 12)
        #expect(recorded.map(\.number) == (1...12).reversed().map(String.init))
    }

    @Test func chapterPaginationStopsAtFiftyAndReportsIncomplete() async throws {
        var replies: [String: Data] = [:]
        for page in 0..<51 { replies[page == 0 ? "/series" : "/p\(page)"] = feed(book(page), next: page < 50 ? "/p\(page + 1)" : nil) }
        let transport = ServerFixtureTransport(replies)
        let base = source()
        let adapter = ServerSource(record: base.record, catalog: base.catalog, transport: transport,
            redactedHref: base.redactedHref, contentPolicy: .opdsEvidenceOnly)
        await #expect(throws: ServerError.incomplete) { try await adapter.chapters(mangaId: mangaID) }
        #expect(await transport.requests.count == 50)
        await #expect(throws: ServerError.unreachable) {
            try await source(["/series": feed(book(1), next: "/missing")]).chapters(mangaId: mangaID)
        }
        await #expect(throws: ServerError.incomplete) {
            try await source(["/series": feed(book(1), next: "/series")]).chapters(mangaId: mangaID)
        }
    }

    @Test func suwayomiBookDetailsSupplyStreams() async throws {
        let listed = "<entry><title>Chapter 3</title><link rel=\"subsection\" type=\"application/atom+xml;type=entry\" href=\"/detail\"/></entry>"
        let chapters = try await source(["/series": feed(listed), "/detail": feed(book(3))]).chapters(mangaId: mangaID)
        #expect(chapters.count == 1)
        #expect(chapters.first?.id == "2|/pages/3/{pageNumber}")
        await #expect(throws: ServerError.incomplete) {
            try await source(["/series": feed(listed), "/detail": feed(book(3) + book(4))]).chapters(mangaId: mangaID)
        }
        await #expect(throws: ServerError.unreachable) { try await source(["/series": feed(listed)]).chapters(mangaId: mangaID) }
        await #expect(throws: ServerError.noStreamableBooks) {
            try await source(["/series": feed("<entry><id>/book/1</id><title>EPUB</title></entry>")]).chapters(mangaId: mangaID)
        }
    }

    @Test func allConversionPathsStampIdentityAndRedactKeys() async throws {
        let entry = "<entry><title>Private title</title><link rel=\"subsection\" href=\"/api/opds/TESTKEY0000/series/1\"/><link rel=\"http://opds-spec.org/image/thumbnail\" href=\"/cover?apiKey=TESTKEY0000\"/></entry>"
        let adapter = source(["/new": feed(entry), "/api/opds/{key}/series/1": feed("")], latest: URL(string: "https://server.local/new")!)
        let results = try await adapter.newTitles(limit: 1, offset: 0)
        let manga = try #require(results.first)
        #expect(manga.sourceId == adapter.id)
        #expect(!manga.id.contains("TESTKEY0000"))
        #expect(manga.coverURL?.absoluteString.contains("TESTKEY0000") == false)
        #expect(manga.coverURL?.query?.contains("apiKey=") == true)
        let recovered = try await adapter.manga(id: manga.id)
        #expect(recovered?.sourceId == adapter.id)
    }

    @Test func adultSwitchFiltersDiscoveryOnly() async throws {
        let entry = "<entry><title>Adult</title><link rel=\"subsection\" href=\"/series/1\"/></entry>"
        let base = source(["/new": feed(entry), "/series/1": feed(book(1))], latest: URL(string: "https://server.local/new")!)
        let policy = ServerContentPolicy(isNSFW: false, declaresAdultTitles: true, rating: { _ in "erotica" })
        let filtered = ServerSource(record: base.record, catalog: base.catalog, transport: base.transport,
            redactedHref: base.redactedHref, contentPolicy: policy, showAdultContent: { false })
        #expect(try await filtered.newTitles(limit: 1, offset: 0).isEmpty)
        let id = "11111111-1111-1111-1111-111111111111|/series/1"
        #expect(try await filtered.manga(id: id)?.title == "Series")
        #expect(try await filtered.chapters(mangaId: id).count == 1)
        let visible = ServerSource(record: base.record, catalog: base.catalog, transport: base.transport,
            redactedHref: base.redactedHref, contentPolicy: policy, showAdultContent: { true })
        #expect(try await visible.newTitles(limit: 1, offset: 0).count == 1)
    }

    @Test func listingPagesFollowNextWithoutWholeLibraryFetch() async throws {
        func entry(_ title: String, id: Int) -> String {
            "<entry><title>\(title)</title><link rel=\"subsection\" href=\"/series/\(id)\"/></entry>"
        }
        let first = feed(entry("Adult", id: 1) + entry("Visible", id: 2), next: "/page?cursor=zero-based-server-value")
        let second = feed(entry("Third", id: 3))
        let transport = ServerFixtureTransport(["/new": first, "/page?cursor=zero-based-server-value": second])
        let base = source(latest: URL(string: "https://server.local/new")!)
        let policy = ServerContentPolicy(isNSFW: false, declaresAdultTitles: true, rating: {
            $0.title == "Adult" ? "pornographic" : nil
        })
        let adapter = ServerSource(record: base.record, catalog: base.catalog, transport: transport,
            redactedHref: base.redactedHref, contentPolicy: policy, showAdultContent: { false })
        #expect(try await adapter.newTitles(limit: 1, offset: 0).isEmpty)
        #expect(await transport.requests.count == 1)
        #expect(try await adapter.newTitles(limit: 1, offset: 1).map(\.title) == ["Visible"])
        let beforeNext = await transport.requests.count
        #expect(try await adapter.newTitles(limit: 1, offset: 2).map(\.title) == ["Third"])
        #expect(await transport.requests.count == beforeNext + 1)
        #expect(await transport.requests.last?.query == "cursor=zero-based-server-value")
        await #expect(throws: ServerError.incomplete) { try await adapter.newTitles(limit: 1, offset: 10) }
    }

    @Test func cancellationBetweenChapterPagesStopsFurtherRequests() async throws {
        let base = source()
        let transport = CancellingServerTransport(first: feed(book(1), next: "/next"))
        let adapter = ServerSource(record: base.record, catalog: base.catalog, transport: transport,
            redactedHref: base.redactedHref, contentPolicy: .opdsEvidenceOnly)
        let raw = mangaID
        let task = Task { try await adapter.chapters(mangaId: raw) }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(await transport.requests == 1)
    }
}

private actor CancellingServerTransport: ServerTransport {
    let first: Data
    private(set) var requests = 0
    init(first: Data) { self.first = first }
    func get(_ url: URL) throws -> Data {
        requests += 1
        withUnsafeCurrentTask { $0?.cancel() }
        return first
    }
}


extension ServerSourceTests {
    // Synthetic SeriesDto JSON bodies based on Komga 1.30.3's published schema.
    @Test(arguments: [17, 18, 19]) func komgaNativeAgeRating(age: Int) async throws {
        let record = ServerRecord(name: "Komga", catalogURL: URL(string: "https://server.local/base/opds/v1.2/catalog")!)
        let listing = Data("""
        <feed xmlns="http://www.w3.org/2005/Atom"><title>Latest</title>
        <author><name>Komga</name><uri>https://github.com/gotson/komga</uri></author>
        <entry><title>Series</title><link rel="subsection" href="/base/opds/v1.2/series/one"/></entry></feed>
        """.utf8)
        let transport = ServerFixtureTransport(["/latest": listing,
            "/base/api/v1/series/one": Data("{\"metadata\":{\"ageRating\":\(age)}}".utf8)])
        let source = ServerSource(record: record,
            catalog: ServerCatalog(search: nil, searchBaseURL: nil, newTitlesURL: URL(string: "https://server.local/latest")!),
            transport: transport, redactedHref: { $0 }, contentPolicy: .opdsEvidenceOnly, showAdultContent: { false })
        let result = try await source.newTitles(limit: 20, offset: 0)
        #expect(result.count == (age >= 18 ? 0 : 1))
        #expect(await transport.requests.count == 2)
    }
}
