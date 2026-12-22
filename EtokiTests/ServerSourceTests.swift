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

@Suite struct KomgaRatingTests {
    // Synthetic JSON from the published SeriesDto schema, never server recordings.
    @Test(arguments: ["{\"metadata\":{\"ageRating\":17}}", "{\"metadata\":{\"ageRating\":null}}", "{\"metadata\":{}}"])
    func visibleBodies(_ body: String) async throws {
        #expect(try await read(Data(body.utf8)) == .visible)
    }

    @Test(arguments: ["{\"metadata\":{\"ageRating\":\"18\"}}", "{", "{\"metadata\":null}",
                      "{\"metadata\":{\"ageRating\":true}}", "{\"metadata\":{\"ageRating\":2147483648}}"])
    func unreadableBodies(_ body: String) async throws {
        #expect(try await read(Data(body.utf8)) == .unreadable)
    }

    @Test func oversizedAndFailures() async throws {
        #expect(try await read(Data(repeating: 32, count: OPDSFeedParser.maximumBytes + 1)) == .unreadable)
        for error in [ServerError.unauthorized, .httpStatus(404), .httpStatus(500), .tooLarge] {
            #expect(try await KomgaRating.read(url, transport: Failing(error: error)) == .unreadable)
        }
        #expect(try await KomgaRating.read(url, transport: Failing(error: URLError(.timedOut))) == .unreadable)
        await #expect(throws: CancellationError.self) {
            try await KomgaRating.read(url, transport: Failing(error: CancellationError()))
        }
        await #expect(throws: CancellationError.self) {
            try await KomgaRating.read(url, transport: Failing(error: URLError(.cancelled)))
        }
    }

    @Test func hostileComponentsAndBasePath() throws {
        let record = ServerRecord(name: "Test", catalogURL: URL(string: "https://server.local/proxy/opds/v1.2/catalog")!)
        let good = URL(string: "https://server.local/proxy/opds/v1.2/series/a%20b")!
        #expect(try KomgaRating.url(for: good, record: record)?.path == "/proxy/api/v1/series/a b")
        for id in ["a/b", "%2F", "%252F", "%5C", ".", "..", "a?x=1", "a#fragment", ""] {
            let candidate = URL(string: "https://server.local/proxy/opds/v1.2/series/" + id)!
            #expect(throws: ServerError.self) { try KomgaRating.url(for: candidate, record: record) }
        }
    }

    private var url: URL { URL(string: "https://server.local/api/v1/series/one")! }
    private func read(_ bytes: Data) async throws -> KomgaRating {
        try await KomgaRating.read(url, transport: ServerFixtureTransport([url.path: bytes]))
    }
    private struct Failing: ServerTransport {
        let error: Error
        func get(_ url: URL) async throws -> Data { throw error }
    }
}

@Suite @MainActor struct KomgaPagingTests {
    @Test func hiddenPagesAreBoundedAndContinueExplicitly() async {
        let loader = PagedMangaLoader(pageSize: 2)
        var offsets: [Int] = []
        loader.loadPages { _, offset in
            offsets.append(offset)
            return MangaListingPage(items: [], consumed: 2, hasMore: true, skipsHiddenPages: true)
        }
        await settled(loader)
        #expect(offsets == Array(stride(from: 0, to: 20, by: 2)))
        #expect(loader.hasMore)
        for _ in 0..<20 { await Task.yield() }
        #expect(offsets.count == 10)
        loader.retry()
        await settled(loader)
        #expect(offsets.count == 20)
        #expect(offsets[10] == 20)
    }

    @Test func unreadablePageStopsAndNoticeClearsOnReload() async {
        let loader = PagedMangaLoader(pageSize: 2)
        var calls = 0
        loader.loadPages { _, _ in
            calls += 1
            return MangaListingPage(items: [], consumed: 2, hasMore: true,
                                    unreadableRatings: true, skipsHiddenPages: true)
        }
        await settled(loader)
        #expect(calls == 1 && loader.hasMore && loader.unreadableRatings)
        loader.load { _, _ in [] }
        #expect(!loader.unreadableRatings)
        await settled(loader)
        #expect(!loader.hasMore)
    }

    @Test func consumesHiddenPageBeforeVisiblePage() async {
        let loader = PagedMangaLoader(pageSize: 2)
        let manga = ServerTestFeed.manga(ServerTestFeed.source(transport: ServerFixtureTransport([:])))
        var offsets: [Int] = []
        loader.loadPages { _, offset in
            offsets.append(offset)
            return MangaListingPage(items: offset == 0 ? [] : [manga], consumed: 2,
                                    hasMore: offset == 0, skipsHiddenPages: true)
        }
        await settled(loader)
        #expect(offsets == [0, 2])
        #expect(loader.items == [manga])
    }

    private func settled(_ loader: PagedMangaLoader) async {
        for _ in 0..<10000 {
            if !loader.isLoading && !loader.isLoadingMore { return }
            await Task.yield()
        }
        Issue.record("Pager did not settle")
    }
}

@Suite struct KomgaListingTests {
    private func source(_ bodies: [String], adult: Bool = false, identity: Bool = true) -> (ServerSource, ServerFixtureTransport) {
        let record = ServerRecord(name: "Test", catalogURL: URL(string: "https://server.local/base/opds/v1.2/catalog")!)
        let author = identity ? "<author><name>Komga</name><uri>https://github.com/gotson/komga</uri></author>" : ""
        let entries = bodies.indices.map {
            "<entry><title>Title \($0)</title><link rel=\"subsection\" href=\"/base/opds/v1.2/series/\($0)\"/></entry>"
        }.joined()
        var replies = ["/latest": Data("<feed xmlns=\"http://www.w3.org/2005/Atom\"><title>Latest</title>\(author)\(entries)</feed>".utf8)]
        for (id, body) in bodies.enumerated() { replies["/base/api/v1/series/\(id)"] = Data(body.utf8) }
        let transport = ServerFixtureTransport(replies)
        return (ServerSource(record: record,
            catalog: ServerCatalog(search: nil, searchBaseURL: nil, newTitlesURL: URL(string: "https://server.local/latest")!),
            transport: transport, redactedHref: { $0 }, contentPolicy: .opdsEvidenceOnly, showAdultContent: { adult }), transport)
    }

    // Synthetic SeriesDto bodies, including deliberately invalid responses.
    @Test func mixedPagePreservesOrderAndReportsUnreadable() async throws {
        let (source, transport) = source(["{\"metadata\":{\"ageRating\":17}}", "{\"metadata\":{\"ageRating\":18}}",
            "{", "{\"metadata\":{\"ageRating\":null}}", "{\"metadata\":{}}"])
        let page = try await source.listingPage(operation: "newTitles", query: "", limit: 20, offset: 0)
        #expect(page.items.map(\.title) == ["Title 0", "Title 3", "Title 4"])
        #expect(page.consumed == 5 && !page.hasMore && page.unreadableRatings)
        #expect(await transport.requests.count == 6)
    }

    @Test func switchOnAndNonKomgaIdentityNeverLookUp() async throws {
        for (adult, identity) in [(true, true), (false, false)] {
            let (source, transport) = source(["{", "{"], adult: adult, identity: identity)
            #expect(try await source.newTitles(limit: 20, offset: 0).count == 2)
            let page = try await source.listingPage(operation: "newTitles", query: "", limit: 20, offset: 0)
            #expect(!page.skipsHiddenPages)
            #expect(await transport.requests.count == 2)
        }
    }

    @Test func recordedOtherServersDoNotLookUp() async throws {
        for dialect in ["kavita", "suwayomi"] {
            let feed = try OPDSFixture.data("\(dialect)/root.xml")
            let (source, transport) = source([])
            await transport.set(feed, for: "/latest")
            // Root navigation entries may be inspected, but must never call the native rating API.
            _ = try? await source.newTitles(limit: 20, offset: 0)
            #expect(await transport.requests.allSatisfy { !$0.path.contains("/api/v1/series/") })
        }
    }

    @Test func identityMustMatchOneFeedAuthor() throws {
        for author in ["<author><name>Komga</name></author>",
                       "<author><name>Other</name><uri>https://github.com/gotson/komga</uri></author>",
                       "<author><name>Komga</name></author><author><uri>https://github.com/gotson/komga</uri></author>"] {
            let data = Data("<feed xmlns=\"http://www.w3.org/2005/Atom\"><title>T</title>\(author)</feed>".utf8)
            #expect(try !OPDSFeedParser.parse(data).isKomga)
        }
        for path in ["komga/search-result.xml", "komga/latest-series-page-1.xml", "komga/latest-series-page-2.xml"] {
            #expect(try OPDSFixture.feed(path).isKomga)
        }
    }
}

extension KomgaListingTests {
    @Test func filteredOffsetsCountFeedEntriesAndDuplicateSeriesLookUpOnce() async throws {
        let (source, transport) = source(["{\"metadata\":{\"ageRating\":18}}", "{\"metadata\":{}}"])
        let first = try await source.listingPage(operation: "newTitles", query: "", limit: 1, offset: 0)
        #expect(first.items.isEmpty && first.consumed == 1 && first.hasMore)
        let second = try await source.listingPage(operation: "newTitles", query: "", limit: 1, offset: 1)
        #expect(second.items.map(\.title) == ["Title 1"])
        #expect(second.consumed == 1 && !second.hasMore)
        let duplicate = """
        <feed xmlns="http://www.w3.org/2005/Atom"><title>T</title>
        <author><name>Komga</name><uri>https://github.com/gotson/komga</uri></author>
        <entry><title>A</title><link rel="subsection" href="/base/opds/v1.2/series/1"/></entry>
        <entry><title>B</title><link rel="subsection" href="/base/opds/v1.2/series/1"/></entry></feed>
        """
        await transport.set(Data(duplicate.utf8), for: "/latest")
        let before = await transport.requests.count
        let page = try await source.listingPage(operation: "newTitles", query: "", limit: 20, offset: 0)
        #expect(page.items.map(\.title) == ["A", "B"])
        #expect(await transport.requests.count == before + 2)
    }

    @Test @MainActor func homeSwitchOffClearsUncheckedResultsAndNoticeOnReload() async throws {
        let flag = KomgaAdultFlag()
        var (source, transport) = source(["{"], adult: true)
        source.showAdultContent = { flag.read() }
        let vm = HomeViewModel(source: source, showAdultContent: { flag.read() })
        vm.loadHome()
        for _ in 0..<10000 { if !vm.newTitles.isEmpty { break }; await Task.yield() }
        #expect(vm.newTitles.count == 1)
        #expect(await transport.requests.count == 1)
        flag.set(false)
        vm.refresh()
        #expect(vm.newTitles.isEmpty)
        for _ in 0..<10000 { if vm.unreadableRatings { break }; await Task.yield() }
        #expect(vm.newTitles.isEmpty && vm.unreadableRatings)
        flag.set(true)
        vm.refresh()
        #expect(!vm.unreadableRatings)
        for _ in 0..<10000 { if !vm.newTitles.isEmpty { break }; await Task.yield() }
        #expect(vm.newTitles.count == 1)
    }
}

private final class KomgaAdultFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = true
    func read() -> Bool { lock.withLock { value } }
    func set(_ newValue: Bool) { lock.withLock { value = newValue } }
}

extension KomgaListingTests {
    @Test @MainActor func malChooserCarriesNoticeAndFreshSearchChecksPolicy() async throws {
        let flag = KomgaAdultFlag()
        let (base, transport) = source(["{"])
        let adapter = ServerSource(record: base.record,
            catalog: ServerCatalog(search: ServerOpenSearch(template: "/latest?q={searchTerms}"),
                                   searchBaseURL: base.record.catalogURL, newTitlesURL: base.catalog.newTitlesURL),
            transport: transport, redactedHref: base.redactedHref, contentPolicy: .opdsEvidenceOnly,
            showAdultContent: { flag.read() })
        let defaults = TestDefaults("KomgaChooser")
        let directory = TestDirectory("KomgaChooser")
        defer { defaults.remove(); directory.remove() }
        let registry = SourceRegistry(sources: [adapter], defaults: defaults.defaults)
        let store = MALSourceChoiceStore(directory: directory.url)
        let candidate = MALDiscoveryCandidate(malId: 42, title: "Title 0", coverURL: nil, reason: .recommendation, resolvedListing: nil)
        func search() async -> MALHubResolution {
            await MALHubResolver(registry: registry, store: store, showAdultContent: flag.read(),
                                 alternativeTitles: { _ in [] }).resolve(candidate: candidate)
        }
        guard case .chooser(let on) = await search() else { Issue.record("Expected unchecked choice"); return }
        #expect(on.flatMap(\.choices).count == 1)
        flag.set(false)
        guard case .notFound(let off) = await search() else { Issue.record("Expected hidden result"); return }
        #expect(off.flatMap(\.choices).isEmpty)
        #expect(off.contains { $0.unreadableRatings })
    }
}

@Suite @MainActor struct DiscoveryReviewTests {
    @Test func categoryReappearancePreservesPagesAndPolicyChangeDropsSeeds() async {
        let seed = ServerTestFeed.manga(ServerTestFeed.source(transport: ServerFixtureTransport([:])))
        let second = Manga(id: "second", sourceId: seed.sourceId, title: "Second",
                           description: "", status: "unknown", year: nil, coverURL: nil, malId: nil)
        let loader = PagedMangaLoader(initialItems: [seed])
        var calls = 0
        let fetch: (Int, Int) async throws -> MangaListingPage = { _, offset in
            calls += 1
            return MangaListingPage(items: offset == 0 ? [seed] : [second], consumed: 24, hasMore: offset == 0)
        }
        loader.loadCategory(showAdult: true, fetch: fetch)
        #expect(loader.initialItems == [seed])
        for _ in 0..<1000 { if !loader.isLoading { break }; await Task.yield() }
        loader.loadMoreIfNeeded(current: seed)
        for _ in 0..<1000 { if !loader.isLoadingMore { break }; await Task.yield() }
        loader.loadCategory(showAdult: true, fetch: fetch)
        #expect(loader.items == [seed, second])
        for _ in 0..<1000 { if !loader.isLoading { break }; await Task.yield() }
        #expect(calls == 2)
        loader.loadCategory(showAdult: false, fetch: fetch)
        #expect(loader.items.isEmpty && loader.initialItems.isEmpty)
        for _ in 0..<1000 { if !loader.isLoading { break }; await Task.yield() }
        #expect(calls == 3)
    }

    @Test func homeRefreshKeepsExistingRailsEvenWhenItFails() async throws {
        let transport = ServerFixtureTransport(["/latest": Data("""
        <feed xmlns="http://www.w3.org/2005/Atom"><title>Latest</title>
        <entry><title>A</title><link rel="subsection" href="/series/1"/></entry></feed>
        """.utf8)])
        let base = ServerTestFeed.source(transport: transport)
        let source = ServerSource(record: base.record,
            catalog: ServerCatalog(search: nil, searchBaseURL: nil, newTitlesURL: URL(string: "https://private.local/latest")!),
            transport: transport, redactedHref: base.redactedHref, contentPolicy: .opdsEvidenceOnly)
        let vm = HomeViewModel(source: source)
        vm.loadHome()
        for _ in 0..<1000 { if !vm.newTitles.isEmpty { break }; await Task.yield() }
        let previous = try #require(vm.newTitles.first)
        vm.popular = [previous]
        vm.latestUpdates = [MangaUpdate(chapterId: "one", manga: previous)]
        await transport.set(nil, for: "/latest")
        vm.refresh()
        #expect(vm.newTitles == [previous] && vm.popular == [previous])
        #expect(vm.latestUpdates.map(\.manga) == [previous])
        for _ in 0..<1000 { if vm.errorMessage != nil { break }; await Task.yield() }
        #expect(vm.errorMessage != nil && vm.newTitles == [previous] && vm.popular == [previous])
        #expect(vm.latestUpdates.map(\.manga) == [previous])
    }
}

extension KomgaListingTests {
    @Test func komgaSeriesWithoutNativeAddressIsHidden() async throws {
        let (source, transport) = source([])
        await transport.set(Data("""
        <feed xmlns="http://www.w3.org/2005/Atom"><title>Latest</title>
        <author><name>Komga</name><uri>https://github.com/gotson/komga</uri></author>
        <entry><title>A</title><link rel="subsection" href="/series/unknown"/></entry></feed>
        """.utf8), for: "/latest")
        let page = try await source.listingPage(operation: "newTitles", query: "", limit: 20, offset: 0)
        #expect(page.items.isEmpty && page.unreadableRatings)
        #expect(await transport.requests.count == 1)
    }
}

extension KomgaListingTests {
    @Test func ratingLoadsUseFourSlotsKeepOrderAndDeduplicate() async throws {
        let (base, fixture) = source(Array(repeating: "{\"metadata\":{\"ageRating\":17}}", count: 8))
        let transport = ReviewRatingTransport(replies: await fixture.replies)
        let adapter = ServerSource(record: base.record, catalog: base.catalog, transport: transport,
                                   redactedHref: base.redactedHref, contentPolicy: .opdsEvidenceOnly, showAdultContent: { false })
        let task = Task { try await adapter.newTitles(limit: 20, offset: 0) }
        for _ in 0..<1000 {
            if await transport.pendingCount >= 4 { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        #expect(await transport.pendingCount == 4)
        await transport.releaseInReverseOrder()
        #expect(try await task.value.map(\.title) == (0..<8).map { "Title \($0)" })
        #expect(await transport.maximum == 4)
        #expect(await transport.completed.prefix(4) == [3, 2, 1, 0])
        #expect(await transport.nativeCalls == 8)
    }

    @Test func cancellingRatingBatchCancelsEveryOutstandingLookup() async throws {
        let (base, fixture) = source(Array(repeating: "{\"metadata\":{}}", count: 8))
        let transport = ReviewRatingTransport(replies: await fixture.replies)
        let adapter = ServerSource(record: base.record, catalog: base.catalog, transport: transport,
                                   redactedHref: base.redactedHref, contentPolicy: .opdsEvidenceOnly, showAdultContent: { false })
        let task = Task { try await adapter.newTitles(limit: 20, offset: 0) }
        for _ in 0..<1000 {
            if await transport.pendingCount >= 4 { break }
            try await Task.sleep(for: .milliseconds(1))
        }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(await transport.pendingCount == 0)
        #expect(await transport.cancelled == 4)
        #expect(await transport.nativeCalls == 4)
    }
}

private actor ReviewRatingTransport: ServerTransport {
    let replies: [String: Data]
    private var pending: [Int: CheckedContinuation<Data, Error>] = [:]
    private var open = false
    private(set) var maximum = 0
    private(set) var nativeCalls = 0
    private(set) var cancelled = 0
    private(set) var completed: [Int] = []
    var pendingCount: Int { pending.count }
    init(replies: [String: Data]) { self.replies = replies }
    func get(_ url: URL) async throws -> Data {
        guard url.path.contains("/api/v1/series/"), let id = Int(url.lastPathComponent) else {
            return replies[url.path]!
        }
        try Task.checkCancellation()
        nativeCalls += 1
        if open { return replies[url.path]! }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pending[id] = continuation
                maximum = max(maximum, pending.count)
            }
        } onCancel: { Task { await self.cancel(id) } }
    }
    func releaseInReverseOrder() {
        open = true
        for id in pending.keys.sorted(by: >) {
            completed.append(id)
            pending.removeValue(forKey: id)?.resume(returning: replies["/base/api/v1/series/\(id)"]!)
        }
    }
    private func cancel(_ id: Int) {
        guard let continuation = pending.removeValue(forKey: id) else { return }
        cancelled += 1
        continuation.resume(throwing: CancellationError())
    }
}

extension DiscoveryReviewTests {
    @Test func emptyRailRequiresHiddenContinuationOrUnreadableRatings() {
        #expect(!MangaListingPage(items: [], consumed: 0, hasMore: false).offersContinuation)
        #expect(!MangaListingPage(items: [], consumed: 20, hasMore: true).offersContinuation)
        #expect(!MangaListingPage(items: [], consumed: 20, hasMore: false,
                                 hiddenTitlesSkipped: true).offersContinuation)
        #expect(MangaListingPage(items: [], consumed: 20, hasMore: true,
                                hiddenTitlesSkipped: true).offersContinuation)
        #expect(MangaListingPage(items: [], consumed: 20, hasMore: false,
                                unreadableRatings: true).offersContinuation)
    }
}
