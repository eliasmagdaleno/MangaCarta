import CryptoKit
import XCTest
@testable import Etoki

private enum MangaKatanaFixture {
    static let root = FixtureSite.root.appendingPathComponent("mangakatana")
    static let listing = "mikadono-sanshimai-wa-angai-choroi.26380"
    static let chapter = listing + "/c228"
    static let base = "https://mangakatana.com"

    static func data(_ name: String) throws -> Data { try Data(contentsOf: root.appendingPathComponent(name)) }
    static func text(_ name: String) throws -> String { try String(contentsOf: root.appendingPathComponent(name), encoding: .utf8) }
    static func object(_ name: String) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data(name)) as? [String: Any])
    }
    static func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    static func card(_ id: String, title: String = "Title", genre: String = "", chapter: String = "c2") -> String {
        """
        <div class="item"><div class="wrap_img"><img data-src="/preferred.jpg" lazy-src="/lazy.jpg" src="/fallback.jpg"></div>
        <h3 class="title"><a href="/manga/\(id)">\(title)</a></h3>
        <div class="genres"><a>\(genre)</a></div><div class="chapters">
        <div class="chapter"><a href="/manga/\(id)/\(chapter)">Chapter 2</a></div></div></div>
        """
    }
    static func feed(_ ids: [String], section: String = "book_list") -> String {
        "<div id=\"\(section)\">" + ids.map { card($0) }.joined() + "</div>"
    }
}

private actor MangaKatanaTransport: HostHTTPTransport {
    struct Call {
        let url: String
        let method: String?
        let referer: String?
    }
    private struct Response {
        let body: String
        let status: Int
        let headers: [String: String]
    }
    private var responses: [String: Response] = [:]
    private var calls: [Call] = []

    func set(_ url: String, body: String = "", status: Int = 200, headers: [String: String] = [:]) {
        responses[url] = Response(body: body, status: status, headers: headers)
    }
    func recorded() -> [Call] { calls }

    func send(_ request: URLRequest) async throws -> HostHTTPTransportResponse {
        let url = try XCTUnwrap(request.url)
        calls.append(Call(url: url.absoluteString, method: request.httpMethod,
                          referer: request.value(forHTTPHeaderField: "Referer")))
        let response: Response
        if let supplied = responses[url.absoluteString] {
            response = supplied
        } else if let file = fixture(url) {
            response = Response(body: try MangaKatanaFixture.text(file), status: 200, headers: [:])
        } else {
            response = Response(body: "Unrouted hermetic request", status: 599, headers: [:])
        }
        return HostHTTPTransportResponse(statusCode: response.status, url: url,
                                         headers: response.headers, body: Data(response.body.utf8),
                                         connectedPeerAddress: "93.184.216.34")
    }

    private func fixture(_ url: URL) -> String? {
        guard url.host == "mangakatana.com" else { return nil }
        switch url.path {
        case "/": return url.query == nil ? "home.html" : "search.html"
        case "/page/2": return "search-page-2.html"
        case "/latest": return "latest.html"
        case "/latest/page/2": return "latest-page-2.html"
        case "/new-manga": return "new.html"
        case "/new-manga/page/2": return "new-page-2.html"
        case "/manga/" + MangaKatanaFixture.listing: return "detail.html"
        case "/manga/" + MangaKatanaFixture.chapter: return "chapter.html"
        default: return nil
        }
    }
}

private struct MangaKatanaResolver: HostNameResolving {
    func addresses(for host: String) async throws -> [String] { ["93.184.216.34"] }
}

private final class MangaKatanaHost: ExtensionSourceHosting {
    let transport = MangaKatanaTransport()
    func capabilities(for declaration: SourceDeclaration, operation: SourceOperation,
                      invocationID: UUID) -> [ExtensionHostCapability] {
        let client = HostHTTPClient(sourceID: declaration.qualifiedId,
                                    allowedOrigins: declaration.network.httpOrigins,
                                    transport: transport, resolver: MangaKatanaResolver())
        return [HostHTTPJSCapability(client: client)]
    }
}

@MainActor
final class MangaKatanaEngineTests: XCTestCase {
    private var host: MangaKatanaHost!
    private var source: ExtensionSource!
    private var sourceJSON: [String: Any]!
    private let sourceID = "88888888-8888-4888-8888-888888888888:mangakatana"

    override func setUpWithError() throws {
        try super.setUpWithError()
        host = MangaKatanaHost()
        let index = try MangaKatanaFixture.object("index.json")
        let bundle = try XCTUnwrap((index["bundles"] as? [[String: Any]])?.first)
        sourceJSON = try XCTUnwrap((bundle["sources"] as? [[String: Any]])?.first)
        source = try makeSource(sourceJSON)
    }

    private func declaration(_ object: [String: Any]) throws -> SourceDeclaration {
        let data = try JSONSerialization.data(withJSONObject: object)
        return try PortFixtures.declaration(XCTUnwrap(String(data: data, encoding: .utf8)), qualifiedId: sourceID)
    }

    private func makeSource(_ object: [String: Any], showAdult: Bool = true) throws -> ExtensionSource {
        let value = try declaration(object)
        let lifecycle = SourceLifecycleRegistry()
        try lifecycle.register(value)
        return ExtensionSource(declaration: value, script: try MangaKatanaFixture.text("engine.js"), isNSFW: false,
                               lifecycle: lifecycle, host: host, declaresAdultTitles: true, showAdultContent: { showAdult })
    }

    private func invoke(_ operation: SourceOperation, _ request: [String: Any],
                        declaration value: SourceDeclaration? = nil) async throws -> [String: Any] {
        let selected = value ?? source.declaration
        let runtime = ExtensionRuntime(bundleScript: try MangaKatanaFixture.text("engine.js"), declaration: selected,
                                       capabilities: host.capabilities(for: selected, operation: operation, invocationID: UUID()))
        let result = try await runtime.invoke(operation, request: request)
        return try XCTUnwrap(result as? [String: Any])
    }

    private func page(_ operation: SourceOperation, cursor: String? = nil, query: String = "") async throws -> [String: Any] {
        var request: [String: Any] = ["page": ["cursor": cursor.map { $0 as Any } ?? NSNull(), "limit": 2]]
        if operation == .search { request["query"] = query }
        return try await invoke(operation, request)
    }

    private func expectInvocationError(_ code: ExtensionHostErrorCode, operation: SourceOperation,
                                       request: [String: Any], declaration value: SourceDeclaration? = nil) async {
        do {
            _ = try await invoke(operation, request, declaration: value)
            XCTFail("Expected \(code.rawValue) for \(operation)")
        } catch let error as ExtensionInvocationError {
            XCTAssertEqual(error.code, code)
        } catch { XCTFail("Unexpected error: \(error)") }
    }

    func testIndexPinsEngineAndExactSourcePolicy() throws {
        let data = try MangaKatanaFixture.data("index.json")
        let result = RepositoryIndexValidator.validate(json: data, indexURL: try XCTUnwrap(URL(string: "https://example.test/index.json")))
        guard case .success = result else { return XCTFail("Index rejected: \(result)") }
        let root = try MangaKatanaFixture.object("index.json")
        let bundle = try XCTUnwrap((root["bundles"] as? [[String: Any]])?.first)
        XCTAssertEqual(bundle["id"] as? String, "mangakatana")
        XCTAssertEqual(bundle["version"] as? Int, 3)
        XCTAssertEqual(bundle["scriptSHA256"] as? String, try MangaKatanaFixture.digest(MangaKatanaFixture.data("engine.js")))
        XCTAssertEqual(source.declaration.engine, "mangaKatana")
        XCTAssertEqual(source.declaration.adult, .mixed)
        XCTAssertEqual(source.declaration.languages.tags, ["en"])
        XCTAssertEqual(source.declaration.network.httpOrigins, [MangaKatanaFixture.base])
        XCTAssertEqual(source.declaration.network.browserOrigins, [MangaKatanaFixture.base])
        XCTAssertEqual(source.declaration.network.assetOrigins, [MangaKatanaFixture.base, "https://i1.mangakatana.com"])
        let network = try XCTUnwrap(sourceJSON["network"] as? [String: Any])
        XCTAssertNil(network["openAssetOrigins"])
        XCTAssertNil(network["imageLoadReports"])
        let api = try XCTUnwrap(sourceJSON["hostAPI"] as? [String: String])
        XCTAssertEqual(api, ["minimum": "1.0", "maximumExclusive": "2.0"])
        let config = try XCTUnwrap(sourceJSON["configuration"] as? [String: Any])
        XCTAssertEqual(config["assetOrigins"] as? [String], source.declaration.network.assetOrigins)
        XCTAssertEqual(config["pageArray"] as? String, "thzq")
    }

    func testRepositoryAppendPreservesEveryPublishedBundle() throws {
        let previous = try MangaKatanaFixture.object("previous-index.json")
        let proposed = try MangaKatanaFixture.object("repository-index.json")
        let old = try XCTUnwrap(previous["bundles"] as? [[String: Any]])
        let new = try XCTUnwrap(proposed["bundles"] as? [[String: Any]])
        XCTAssertEqual(new.count, old.count + 1)
        XCTAssertEqual(NSArray(array: Array(new.dropLast())), NSArray(array: old))
        let fixture = try MangaKatanaFixture.object("index.json")
        XCTAssertEqual(new.last as NSDictionary?, (fixture["bundles"] as? [[String: Any]])?.first as NSDictionary?)
        XCTAssertEqual(proposed["name"] as? String, previous["name"] as? String)
    }

    func testRecordedHTMLMatchesCaptureChecksums() throws {
        let provenance = try MangaKatanaFixture.object("provenance.json")
        let responses = try XCTUnwrap(provenance["responses"] as? [[String: Any]])
        XCTAssertGreaterThanOrEqual(responses.count, 12)
        for response in responses {
            let file = try XCTUnwrap(response["file"] as? String)
            XCTAssertEqual(response["sha256"] as? String, try MangaKatanaFixture.digest(MangaKatanaFixture.data(file)), file)
        }
    }

    func testRealSearchParsesTitleCoverAndQualifiedIdentity() async throws {
        let values = try await source.search(title: "mikadono", limit: 20, offset: 0)
        XCTAssertEqual(values.count, 20)
        XCTAssertEqual(values.first?.id, MangaKatanaFixture.listing)
        XCTAssertEqual(values.first?.title, "Mikadono Sanshimai wa Angai, Choroi")
        XCTAssertEqual(values.first?.coverURL?.absoluteString, MangaKatanaFixture.base + "/imgs/cover/09c/20/9c49e.jpg")
        XCTAssertTrue(values.allSatisfy { $0.sourceId == sourceID })
        XCTAssertNil(values.first?.contentRating)
        let calls = await host.transport.recorded()
        XCTAssertEqual(calls.map(\.url), [MangaKatanaFixture.base + "/?search=mikadono&search_by=m_name"])
        XCTAssertTrue(calls.allSatisfy { $0.method == "GET" && $0.referer == nil })
    }

    func testRealDetailParsesAuthorsDescriptionGenresAndUnknownRating() async throws {
        let value = try await source.mangaDetail(id: MangaKatanaFixture.listing)
        XCTAssertEqual(value.authors, ["Hirakawa Aya"])
        XCTAssertEqual(value.status, "ongoing")
        XCTAssertTrue(value.description.hasPrefix("Though Ayase Yuu"))
        XCTAssertTrue(value.description.contains("mother's friend"))
        XCTAssertEqual(value.tags.map(\.name), ["Shounen", "Romance", "Comedy", "Harem", "School Life"])
        XCTAssertNil(value.contentRating)
    }

    func testRealChaptersPreserveFullPathsOrderNumbersAndDates() async throws {
        let values = try await source.chapters(mangaId: MangaKatanaFixture.listing)
        XCTAssertEqual(values.count, 235)
        XCTAssertEqual(values.first?.id, MangaKatanaFixture.chapter)
        XCTAssertEqual(values.first?.number, "228")
        XCTAssertEqual(values.first?.title, "Chapter 228: Hang in there, do your best")
        XCTAssertEqual(values.first?.date, ISO8601DateFormatter().date(from: "2026-12-07T00:00:00Z"))
        XCTAssertTrue(values.allSatisfy { $0.id.hasPrefix(MangaKatanaFixture.listing + "/c") && $0.groups == nil })
        XCTAssertEqual(Set(values.map(\.id)).count, values.count)
    }

    func testRealPagesPreserveInlineArrayOrderAndHaveNoHeaders() async throws {
        let value = try await invoke(.pages, ["chapterId": MangaKatanaFixture.chapter, "quality": "original"])
        let validator = ExtensionDomainValidator(assetOrigins: source.declaration.network.assetOrigins)
        let pages = try validator.validatePages(value).value
        XCTAssertEqual(pages.count, 18)
        XCTAssertEqual(pages.first?.url.host, "i1.mangakatana.com")
        XCTAssertTrue(pages.first?.url.absoluteString.hasSuffix("/0.jpg") == true)
        XCTAssertTrue(pages.last?.url.absoluteString.hasSuffix("/17.jpg") == true)
        XCTAssertEqual(pages.map { $0.url.lastPathComponent }, (0..<18).map { "\($0).jpg" })
        let raw = try XCTUnwrap(value["items"] as? [[String: Any]])
        XCTAssertTrue(raw.allSatisfy { ($0["headers"] as? [String: String])?.isEmpty == true })
        let adapted = try await source.pageURLs(chapterId: MangaKatanaFixture.chapter, preferDataSaver: true)
        XCTAssertEqual(adapted, pages.map(\.url))
    }

    func testPopularIsFiniteHotMangaInSiteOrder() async throws {
        let first = try await source.popular(limit: 20, offset: 0)
        let second = try await source.popular(limit: 20, offset: 20)
        let end = try await source.popular(limit: 20, offset: 40)
        XCTAssertEqual(first.count, 20)
        XCTAssertEqual(second.count, 15)
        XCTAssertTrue(end.isEmpty)
        XCTAssertEqual(first.prefix(2).map(\.id), ["artemis-under-the-same-roof.27628", "rokus-house-of-oddities.27918"])
        XCTAssertEqual(first.first?.coverURL?.absoluteString, MangaKatanaFixture.base + "/imgs/cover/09c/27/9ba49.webp")
        XCTAssertEqual(Set((first + second).map(\.id)).count, 35)
        let calls = await host.transport.recorded()
        XCTAssertEqual(calls.map(\.url), [MangaKatanaFixture.base + "/", MangaKatanaFixture.base + "/"])
    }

    func testLatestAndNewTitlesUseDistinctRealFeedsAndChapterIDs() async throws {
        let latest = try await source.latestUpdates(limitTitles: 20, offset: 0)
        let new = try await source.newTitles(limit: 20, offset: 0)
        XCTAssertEqual(latest.count, 20)
        XCTAssertEqual(new.count, 20)
        XCTAssertEqual(latest.first?.chapterId,
                       "my-female-friends-are-surprisingly-willing-to-let-me-do-it-if-i-ask-for-it.27301/c33.5")
        XCTAssertTrue(latest.allSatisfy { $0.chapterId.hasPrefix($0.manga.id + "/c") })
        XCTAssertEqual(new.first?.id, "sugaki-motomes-graduation-from-being-a-loser%e2%99%a1.27974")
        XCTAssertNotEqual(latest.first?.manga.id, new.first?.id)
        let calls = await host.transport.recorded()
        XCTAssertEqual(calls.map(\.url), [MangaKatanaFixture.base + "/latest", MangaKatanaFixture.base + "/new-manga"])
    }

    func testRealSecondPagesFollowEachEndpoint() async throws {
        let searchOne = try await source.search(title: "mikadono", limit: 20, offset: 0)
        let searchTwo = try await source.search(title: "mikadono", limit: 20, offset: 20)
        let latestOne = try await source.latestUpdates(limitTitles: 20, offset: 0)
        let latestTwo = try await source.latestUpdates(limitTitles: 20, offset: 20)
        let newOne = try await source.newTitles(limit: 20, offset: 0)
        let newTwo = try await source.newTitles(limit: 20, offset: 20)
        XCTAssertTrue(Set(searchOne.map(\.id)).isDisjoint(with: Set(searchTwo.map(\.id))))
        XCTAssertNotEqual(latestOne.first?.chapterId, latestTwo.first?.chapterId)
        XCTAssertTrue(Set(newOne.map(\.id)).isDisjoint(with: Set(newTwo.map(\.id))))
        let urls = await host.transport.recorded().map(\.url)
        XCTAssertTrue(urls.contains(MangaKatanaFixture.base + "/page/2?search=mikadono&search_by=m_name"))
        XCTAssertTrue(urls.contains(MangaKatanaFixture.base + "/latest/page/2"))
        XCTAssertTrue(urls.contains(MangaKatanaFixture.base + "/new-manga/page/2"))
    }

    func testRequestedLimitPagingAcrossShortSitePagesHasNoGaps() async throws {
        let firstURL = MangaKatanaFixture.base + "/?search=a%20%26%20b&search_by=m_name"
        await host.transport.set(firstURL, body: MangaKatanaFixture.feed(["one.1", "two.2", "three.3"]))
        await host.transport.set(MangaKatanaFixture.base + "/page/2?search=a%20%26%20b&search_by=m_name",
                                 body: MangaKatanaFixture.feed(["four.4", "five.5"]))
        let first = try await source.search(title: "a & b", limit: 2, offset: 0)
        let second = try await source.search(title: "a & b", limit: 2, offset: 2)
        let third = try await source.search(title: "a & b", limit: 2, offset: 4)
        XCTAssertEqual(first.map(\.id), ["one.1", "two.2"])
        XCTAssertEqual(second.map(\.id), ["three.3"])
        XCTAssertEqual(third.map(\.id), ["four.4", "five.5"])
        await host.transport.set(MangaKatanaFixture.base + "/?search=short&search_by=m_name",
                                 body: MangaKatanaFixture.feed(["six.6", "seven.7", "eight.8"]))
        await host.transport.set(MangaKatanaFixture.base + "/page/2?search=short&search_by=m_name",
                                 body: MangaKatanaFixture.feed(["nine.9", "ten.10"]))
        let shortFirst = try await source.search(title: "short", limit: 5, offset: 0)
        let shortSecond = try await source.search(title: "short", limit: 5, offset: 5)
        XCTAssertEqual(shortFirst.map(\.id), ["six.6", "seven.7", "eight.8"])
        XCTAssertEqual(shortSecond.map(\.id), ["nine.9", "ten.10"])
    }

    func testEmptyPageTerminatesWithoutAnotherRequest() async throws {
        await host.transport.set(MangaKatanaFixture.base + "/latest", body: "<div id=\"book_list\"></div>")
        let first = try await source.latestUpdates(limitTitles: 2, offset: 0)
        let second = try await source.latestUpdates(limitTitles: 2, offset: 2)
        XCTAssertTrue(first.isEmpty && second.isEmpty)
        let calls = await host.transport.recorded()
        XCTAssertEqual(calls.count, 1)
    }

    /// With exactly one match the site redirects to that title's page instead of listing it.
    func testASearchWithOneMatchReturnsTheTitleItRedirectsTo() async throws {
        await host.transport.set(MangaKatanaFixture.base + "/?search=angai&search_by=m_name", status: 302,
                                 headers: ["Location": MangaKatanaFixture.base + "/manga/" + MangaKatanaFixture.listing])
        let values = try await source.search(title: "angai", limit: 20, offset: 0)
        XCTAssertEqual(values.map(\.id), [MangaKatanaFixture.listing])
        XCTAssertEqual(values.first?.title, "Mikadono Sanshimai wa Angai, Choroi")
        XCTAssertEqual(values.first?.coverURL?.absoluteString, MangaKatanaFixture.base + "/imgs/cover/09c/20/9c49e.jpg")
        XCTAssertEqual(values.first?.status, "ongoing")
        XCTAssertNil(values.first?.contentRating)

        let only = try await page(.search, query: "angai")
        XCTAssertEqual(only["exhausted"] as? Bool, true)
        XCTAssertTrue(only["nextCursor"] is NSNull)
    }

    /// The adult filter relies on this rating, so a lone match must carry it as a listed one does.
    func testASearchWithOneAdultMatchKeepsItsRating() async throws {
        let title = MangaKatanaFixture.base + "/manga/lone.7"
        await host.transport.set(MangaKatanaFixture.base + "/?search=lone&search_by=m_name", status: 302,
                                 headers: ["Location": title])
        await host.transport.set(title, body: """
        <div id="single_book"><h1 class="heading">Lone</h1><div class="genres"><a>Adult</a></div></div>
        """)
        let all = try await source.search(title: "lone", limit: 20, offset: 0)
        XCTAssertEqual(all.map(\.contentRating), ["erotica"])
        let filtered = try makeSource(sourceJSON, showAdult: false)
        let hidden = try await filtered.search(title: "lone", limit: 20, offset: 0)
        XCTAssertTrue(hidden.isEmpty)
    }

    func testCapturedEmptySearchAndLater404Terminate() async throws {
        await host.transport.set(MangaKatanaFixture.base + "/?search=zzzzmangacartanoresult&search_by=m_name",
                                 body: try MangaKatanaFixture.text("search-empty.html"))
        let empty = try await source.search(title: "zzzzmangacartanoresult", limit: 2, offset: 0)
        XCTAssertTrue(empty.isEmpty)
        for operation in [SourceOperation.search, .latestUpdates, .newTitles] {
            let path = operation == .search ? "/?search=end&search_by=m_name" : operation == .newTitles ? "/new-manga" : "/latest"
            let later = operation == .search ? "/page/2?search=end&search_by=m_name" : path + "/page/2"
            await host.transport.set(MangaKatanaFixture.base + path, body: MangaKatanaFixture.feed(["only.1"]))
            await host.transport.set(MangaKatanaFixture.base + later,
                                     body: try MangaKatanaFixture.text("latest-end.html"), status: 404)
            let first = try await page(operation, query: "end")
            let cursor = try XCTUnwrap(first["nextCursor"] as? String)
            do {
                let last = try await page(operation, cursor: cursor, query: "end")
                XCTAssertEqual(last["exhausted"] as? Bool, true)
                XCTAssertTrue(last["nextCursor"] is NSNull)
                XCTAssertEqual((last["items"] as? [Any])?.count, 0)
            } catch { XCTFail("A later-page 404 must end the feed: \(error)") }
        }
    }

    func testFirstPage404AndDetailChapterPageFailuresRemainHTTP() async throws {
        for path in ["/", "/manga/" + MangaKatanaFixture.listing, "/manga/" + MangaKatanaFixture.chapter] {
            await host.transport.set(MangaKatanaFixture.base + path, status: 404)
        }
        do {
            _ = try await source.popular(limit: 2, offset: 0)
            XCTFail("First-page 404 accepted")
        } catch let error as ExtensionSourceError { XCTAssertEqual(error, .http(status: 404)) }
        do {
            _ = try await source.mangaDetail(id: MangaKatanaFixture.listing)
            XCTFail("Detail 404 accepted")
        } catch let error as ExtensionSourceError { XCTAssertEqual(error, .http(status: 404)) }
        do {
            _ = try await source.chapters(mangaId: MangaKatanaFixture.listing)
            XCTFail("Chapter-list 404 accepted")
        } catch let error as ExtensionSourceError { XCTAssertEqual(error, .http(status: 404)) }
        do {
            _ = try await source.pageURLs(chapterId: MangaKatanaFixture.chapter, preferDataSaver: false)
            XCTFail("Reader 404 accepted")
        } catch let error as ExtensionSourceError { XCTAssertEqual(error, .http(status: 404)) }
    }

    func testRateLimitRetainsRetryAfterAndServerFailureStatus() async throws {
        await host.transport.set(MangaKatanaFixture.base + "/", status: 429, headers: ["Retry-After": "37"])
        do {
            _ = try await source.popular(limit: 2, offset: 0)
            XCTFail("429 accepted")
        } catch let error as ExtensionSourceError { XCTAssertEqual(error, .rateLimited(retryAfterSeconds: 37)) }
        await host.transport.set(MangaKatanaFixture.base + "/latest", status: 503)
        do {
            _ = try await source.latestUpdates(limitTitles: 2, offset: 0)
            XCTFail("503 accepted")
        } catch let error as ExtensionSourceError { XCTAssertEqual(error, .http(status: 503)) }
    }

    func testEntitiesLazyCoverPrecedenceAndScope() async throws {
        let body = "<div id=\"hot_book\">" + MangaKatanaFixture.card("entity.1", title: "A &amp; B &#039; &#x2661; &lt;Kind&gt;") + "</div>"
            + MangaKatanaFixture.feed(["sidebar.2"])
        await host.transport.set(MangaKatanaFixture.base + "/", body: body)
        let values = try await source.popular(limit: 20, offset: 0)
        XCTAssertEqual(values.map(\.id), ["entity.1"])
        XCTAssertEqual(values.first?.title, "A & B ' ♡ <Kind>")
        XCTAssertEqual(values.first?.coverURL?.absoluteString, MangaKatanaFixture.base + "/preferred.jpg")
    }

    func testOnlyExplicitGenreEvidenceProducesRatings() async throws {
        for (id, genre, expected) in [("unknown.1", "Action", nil), ("ecchi.2", "Ecchi", "suggestive"),
                                       ("adult.3", "Adult", "erotica"), ("erotica.4", "Erotica", "erotica")] {
            let html = "<div id=\"single_book\"><h1>Title</h1><div class=\"genres\"><a>\(genre)</a></div>"
                + "<div class=\"summary\"><p>A &#039;description&#039;</p></div></div>"
            await host.transport.set(MangaKatanaFixture.base + "/manga/" + id, body: html)
            let detail = try await source.mangaDetail(id: id)
            XCTAssertEqual(detail.contentRating, expected, id)
            XCTAssertEqual(detail.description, "A 'description'")
        }
    }

    func testMixedDiscoveryHidesUnknownAndAdultWhenSwitchIsOff() async throws {
        let html = "<div id=\"book_list\">" + MangaKatanaFixture.card("unknown.1", genre: "Action")
            + MangaKatanaFixture.card("ecchi.2", genre: "Ecchi") + MangaKatanaFixture.card("adult.3", genre: "Adult") + "</div>"
        await host.transport.set(MangaKatanaFixture.base + "/?search=ratings&search_by=m_name", body: html)
        let filtered = try makeSource(sourceJSON, showAdult: false)
        let hidden = try await filtered.search(title: "ratings", limit: 20, offset: 0)
        XCTAssertEqual(hidden.map(\.id), ["ecchi.2"])
        let all = try await source.search(title: "ratings", limit: 20, offset: 0)
        XCTAssertEqual(all.map(\.id), ["unknown.1", "ecchi.2", "adult.3"])
        let detail = try await filtered.mangaDetail(id: MangaKatanaFixture.listing)
        XCTAssertFalse(detail.description.isEmpty) // Direct/library access remains available under ADR-0022 A6.
    }

    func testWebURLPreservesEncodedSlugWithoutDoubleEncoding() async throws {
        let id = "sugaki-motomes-graduation-from-being-a-loser%e2%99%a1.27974"
        let url = try await source.webURL(forManga: id)
        XCTAssertEqual(url?.absoluteString, MangaKatanaFixture.base + "/manga/" + id)
    }

    func testTraversalAndInvalidIDsFailBeforeHTTP() async throws {
        for id in ["../bad.1", "foo.1/../../bad", "https://evil.test/foo.1", "foo%2fbar.1", "foo%252fbar.1", "foo%5cbar.1", "foo.1?x", "foo.1#x"] {
            await expectInvocationError(.invalidRequest, operation: .webURL, request: ["listingId": id])
        }
        for id in ["c1", "foo.1/../c1", "foo.1/c1/extra", "foo.1/%2e%2e", "foo.1/c1?x"] {
            await expectInvocationError(.invalidRequest, operation: .pages, request: ["chapterId": id, "quality": "original"])
        }
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.isEmpty)
    }

    func testLookalikeHostsAndCrossListingChaptersAreRejected() async throws {
        var html = MangaKatanaFixture.feed(["valid.1", "evil.2"])
        html = html.replacingOccurrences(of: "href=\"/manga/evil.2", with: "href=\"https://mangakatana.com.evil.test/manga/evil.2")
        await host.transport.set(MangaKatanaFixture.base + "/?search=hosts&search_by=m_name", body: html)
        let values = try await source.search(title: "hosts", limit: 20, offset: 0)
        XCTAssertEqual(values.map(\.id), ["valid.1"])
        let chapters = """
        <div id="single_book"><h1>Title</h1><div class="chapters"><table>
        <tr><td><div class="chapter"><a href="/manga/valid.1/c2.5">Chapter 2.5: Special</a></div></td></tr>
        <tr><td><div class="chapter"><a href="/manga/other.2/c2.5">Chapter 2.5</a></div></td></tr>
        <tr><td><div class="chapter"><a href="https://mangakatana.com.evil.test/manga/valid.1/c2">Chapter 2</a></div></td></tr>
        </table></div></div>
        """
        await host.transport.set(MangaKatanaFixture.base + "/manga/valid.1", body: chapters)
        let result = try await source.chapters(mangaId: "valid.1")
        XCTAssertEqual(result.map(\.id), ["valid.1/c2.5"])
        XCTAssertEqual(result.first?.number, "2.5")
    }

    func testMalformedAndExecutablePageArraysFailWholeChapter() async throws {
        let invalid = ["", "<script>var other=['https://i1.mangakatana.com/one.jpg'];</script>",
                       "<script>var thzq=[];</script>", "<script>var thzq=['https://i1.mangakatana.com/one.jpg',null];</script>",
                       "<script>var thzq=['https://i1.mangakatana.com/one.jpg',,'https://i1.mangakatana.com/two.jpg'];</script>",
                       "<script>var thzq=['https://i1.mangakatana.com/' + evil()];</script>",
                       "<script>var thzq=decodePages('secret');</script>",
                       #"<script>var decoy=/var thzq=["https:\/\/i1.mangakatana.com\/decoy.jpg"];/; var thzq=['https://i1.mangakatana.com/real.jpg'];</script>"#,
                       "<script>var thzq=['https://i1.mangakatana.com/one.jpg']; var thzq=['https://i1.mangakatana.com/two.jpg'];</script>",
                       "<div data-pages=\"2\"></div><script>var thzq=['https://i1.mangakatana.com/one.jpg'];</script>"]
        for body in invalid {
            await host.transport.set(MangaKatanaFixture.base + "/manga/" + MangaKatanaFixture.chapter, body: body)
            await expectInvocationError(.invalidResponse, operation: .pages,
                                        request: ["chapterId": MangaKatanaFixture.chapter, "quality": "original"])
        }
    }

    func testPageArrayEscapesAndDecoysAreParsedWithoutEvaluation() async throws {
        let html = #"""
        <script>
        // var thzq=['https://evil.test/comment.jpg'];
        var decoy="var thzq=['https://evil.test/string.jpg'];";
        /* var thzq=['https://evil.test/block.jpg']; */
        var thzq=['https:\/\/i1.mangakatana.com\/one\u002ejpg',"https://i1.mangakatana.com/two.jpg",];
        throw new Error('must never run');
        </script>
        """#
        await host.transport.set(MangaKatanaFixture.base + "/manga/" + MangaKatanaFixture.chapter, body: html)
        let pages = try await source.pageURLs(chapterId: MangaKatanaFixture.chapter, preferDataSaver: false)
        XCTAssertEqual(pages.map(\.absoluteString), ["https://i1.mangakatana.com/one.jpg", "https://i1.mangakatana.com/two.jpg"])
    }

    func testInactiveHTMLCommentScriptDoesNotOverrideActiveReaderArray() async throws {
        let html = #"""
        <!-- <div data-pages="9"></div>
        <script>var thzq=["https://i1.mangakatana.com/inactive.jpg"];</script> -->
        <div data-pages="1"></div>
        <script>var thzq=["https://i1.mangakatana.com/real.jpg"];</script>
        """#
        await host.transport.set(MangaKatanaFixture.base + "/manga/" + MangaKatanaFixture.chapter, body: html)
        do {
            let pages = try await source.pageURLs(chapterId: MangaKatanaFixture.chapter, preferDataSaver: false)
            XCTAssertEqual(pages.map(\.absoluteString), ["https://i1.mangakatana.com/real.jpg"])
        } catch { XCTFail("Active reader array failed: \(error)") }
    }

    func testOffListPageOriginsAndMalformedURLsRefuseWholeChapter() async throws {
        for url in ["https://other.test/two.jpg", "https://i1.mangakatana.com.evil.test/two.jpg",
                    "https://i1.mangakatana.com@evil.test/two.jpg", "http://i1.mangakatana.com/two.jpg", "javascript:evil()"] {
            let body = "<script>var thzq=['https://i1.mangakatana.com/one.jpg','\(url)'];</script>"
            await host.transport.set(MangaKatanaFixture.base + "/manga/" + MangaKatanaFixture.chapter, body: body)
            await expectInvocationError(.invalidResponse, operation: .pages,
                                        request: ["chapterId": MangaKatanaFixture.chapter, "quality": "original"])
        }
    }

    func testHostAssetValidatorStillRefusesBroadenedConfiguration() async throws {
        var object = try XCTUnwrap(sourceJSON)
        var config = try XCTUnwrap(object["configuration"] as? [String: Any])
        config["assetOrigins"] = ["https://other.test"]
        object["configuration"] = config
        let modified = try makeSource(object)
        await host.transport.set(MangaKatanaFixture.base + "/manga/" + MangaKatanaFixture.chapter,
                                 body: "<script>var thzq=['https://other.test/one.jpg'];</script>")
        do {
            _ = try await modified.pageURLs(chapterId: MangaKatanaFixture.chapter, preferDataSaver: false)
            XCTFail("Host accepted undeclared image")
        } catch let error as ExtensionSourceError { XCTAssertEqual(error, .invocation(.invalidResponse)) }
    }

    func testOffListCoverIsRefused() async throws {
        let html = MangaKatanaFixture.feed(["one.1"]).replacingOccurrences(of: "/preferred.jpg", with: "https://other.test/cover.jpg")
        await host.transport.set(MangaKatanaFixture.base + "/?search=cover&search_by=m_name", body: html)
        await expectInvocationError(.invalidResponse, operation: .search,
                                    request: ["query": "cover", "page": ["limit": 2, "cursor": NSNull()]])
    }

    func testCursorIsBoundToQueryOperationAndChecksum() async throws {
        await host.transport.set(MangaKatanaFixture.base + "/?search=cursor&search_by=m_name",
                                 body: MangaKatanaFixture.feed(["one.1", "two.2", "three.3"]))
        let first = try await page(.search, query: "cursor")
        let cursor = try XCTUnwrap(first["nextCursor"] as? String)
        for (operation, query, token) in [(SourceOperation.search, "different", cursor), (.newTitles, "", cursor),
                                         (.search, "cursor", String(cursor.dropLast()) + "z")] {
            await expectInvocationError(.invalidRequest, operation: operation,
                                        request: ["query": query, "page": ["limit": 2, "cursor": token]])
        }
        let calls = await host.transport.recorded()
        XCTAssertEqual(calls.count, 1)
    }

    func testMissingConfigurationFailsBeforeTransport() async throws {
        var object = try XCTUnwrap(sourceJSON)
        object["configuration"] = ["baseURL": MangaKatanaFixture.base]
        await expectInvocationError(.invalidRequest, operation: .popular,
                                    request: ["page": ["limit": 2, "cursor": NSNull()]], declaration: try declaration(object))
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.isEmpty)
    }

    func testHostHTTPRefusesConfigurationOutsideDeclaredOrigin() async throws {
        var object = try XCTUnwrap(sourceJSON)
        var config = try XCTUnwrap(object["configuration"] as? [String: Any])
        config["baseURL"] = "https://other.test"
        object["configuration"] = config
        await expectInvocationError(.policyDenied, operation: .popular,
                                    request: ["page": ["limit": 2, "cursor": NSNull()]], declaration: try declaration(object))
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.isEmpty)
    }

    func testSameEngineSupportsConfiguredSyntheticOriginDirectoryAndArray() async throws {
        var object = try XCTUnwrap(sourceJSON)
        object["configuration"] = ["baseURL": "https://synthetic.test", "directory": "titles", "pageArray": "reader_pages",
                                    "assetOrigins": ["https://images.test"]]
        object["network"] = ["httpOrigins": ["https://synthetic.test"], "browserOrigins": ["https://synthetic.test"],
                              "assetOrigins": ["https://images.test"]]
        let second = try makeSource(object)
        let html = MangaKatanaFixture.feed(["one.1"], section: "hot_book")
            .replacingOccurrences(of: "/manga/", with: "/titles/")
            .replacingOccurrences(of: "/preferred.jpg", with: "https://images.test/cover.jpg")
        await host.transport.set("https://synthetic.test/", body: html)
        let values = try await second.popular(limit: 2, offset: 0)
        XCTAssertEqual(values.first?.id, "one.1")
        XCTAssertEqual(values.first?.coverURL?.absoluteString, "https://images.test/cover.jpg")
        await host.transport.set("https://synthetic.test/titles/one.1/c2",
                                 body: "<script>var reader_pages=['https://images.test/one.jpg'];</script>")
        let pages = try await second.pageURLs(chapterId: "one.1/c2", preferDataSaver: false)
        XCTAssertEqual(pages.map(\.absoluteString), ["https://images.test/one.jpg"])
        let url = try await second.webURL(forManga: "one.1")
        XCTAssertEqual(url?.absoluteString, "https://synthetic.test/titles/one.1")
    }

    func testAllExportsRunAtDeclaredMinimumHostAPI10() async throws {
        var object = try XCTUnwrap(sourceJSON)
        object["hostAPI"] = ["minimum": "1.0", "maximumExclusive": "1.1"]
        let minimum = try makeSource(object)
        XCTAssertEqual(minimum.declaration.selectedHostAPIVersion, HostAPIVersion(major: 1, minor: 0))
        do {
            let search = try await minimum.search(title: "mikadono", limit: 2, offset: 0)
            let popular = try await minimum.popular(limit: 2, offset: 0)
            let new = try await minimum.newTitles(limit: 2, offset: 0)
            let latest = try await minimum.latestUpdates(limitTitles: 2, offset: 0)
            let detail = try await minimum.mangaDetail(id: MangaKatanaFixture.listing)
            let chapters = try await minimum.chapters(mangaId: MangaKatanaFixture.listing)
            let pages = try await minimum.pageURLs(chapterId: MangaKatanaFixture.chapter, preferDataSaver: false)
            let url = try await minimum.webURL(forManga: MangaKatanaFixture.listing)
            XCTAssertEqual(search.count, 2)
            XCTAssertEqual(popular.count, 2)
            XCTAssertEqual(new.count, 2)
            XCTAssertEqual(latest.count, 2)
            XCTAssertFalse(detail.description.isEmpty)
            XCTAssertEqual(chapters.count, 235)
            XCTAssertEqual(pages.count, 18)
            XCTAssertEqual(url?.absoluteString, MangaKatanaFixture.base + "/manga/" + MangaKatanaFixture.listing)
        } catch { XCTFail("Declared Host API 1.0 exports failed: \(error)") }
    }
}
