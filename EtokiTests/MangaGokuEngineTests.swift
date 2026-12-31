import CryptoKit
import XCTest
@testable import Etoki

private enum MangaGokuFixture {
    static let root = FixtureSite.root.appendingPathComponent("mangagoku")
    static let base = "https://www.mangagoku.com"
    static let referer = "https://www.mangagoku.com/"
    static let r1 = "https://img-r1.2xstorage.com"
    static let r2 = "https://img-r2.2xstorage.com"
    /// Every image host the owner approved, as exact origins.
    static let imageHosts = [r1, r2, "https://imgs-2.2xstorage.com", "https://storage.waitst.com", "https://storage4.waitst.com"]
    static let listing = "one-piece"
    static let chapter = "one-piece/chapter-1201"

    static func data(_ name: String) throws -> Data { try Data(contentsOf: root.appendingPathComponent(name)) }
    static func text(_ name: String) throws -> String { try String(contentsOf: root.appendingPathComponent(name), encoding: .utf8) }
    static func object(_ name: String) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data(name)) as? [String: Any])
    }
    static func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    static func card(_ id: String, title: String = "Title", cover: String? = nil) -> String {
        let image = cover ?? "\(r1)/thumb/\(id).webp"
        return """
        <div class="group"><div><img src="\(image)" alt="\(title)"/></div><span>Ch 2</span>
        <h3 class="line-clamp-2"><a title="\(title)" href="/manga/\(id)">\(title)</a></h3></div>
        """
    }
    static func feed(_ ids: [String], page: Int = 1, last: Int? = nil) -> String {
        let marker = last.map { "Page <!-- -->\(page)<!-- --> / <!-- -->\($0)" } ?? "Page <!-- -->\(page)"
        return "<span>\(marker)</span><div class=\"grid\">" + ids.map { card($0) }.joined() + "</div>"
    }
    static func book(_ id: String, genres: [String] = ["Action"], extra: String = "") -> String {
        """
        <script type="application/ld+json">{"@context":"https://schema.org","@type":"Book","name":"Title",\
        "url":"\(base)/manga/\(id)","author":[{"@type":"Person","name":"Writer"}],\
        "genre":[\(genres.map { "\"\($0)\"" }.joined(separator: ","))],\
        "description":"A &amp; B"\(extra)}</script><h1>Title</h1>
        """
    }
}

private actor MangaGokuTransport: HostHTTPTransport {
    struct Call {
        let url: String
        let method: String?
        let referer: String?
        let cookie: String?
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
                          referer: request.value(forHTTPHeaderField: "Referer"),
                          cookie: request.value(forHTTPHeaderField: "Cookie")))
        let response: Response
        if let supplied = responses[url.absoluteString] {
            response = supplied
        } else if let route = Self.fixture(url.absoluteString) {
            response = Response(body: try MangaGokuFixture.text(route.file), status: route.status, headers: [:])
        } else {
            response = Response(body: "Unrouted hermetic request", status: 599, headers: [:])
        }
        return HostHTTPTransportResponse(statusCode: response.status, url: url,
                                         headers: response.headers, body: Data(response.body.utf8),
                                         connectedPeerAddress: "93.184.216.34")
    }

    private static func fixture(_ url: String) -> (file: String, status: Int)? {
        let base = MangaGokuFixture.base
        let routes: [String: (file: String, status: Int)] = [
            base + "/search?q=one%20piece": ("search.html", 200),
            base + "/search?q=love": ("search-love.html", 200),
            base + "/search?q=love&page=2": ("search-love-page-2.html", 200),
            base + "/search?q=zzzzmangacartanoresult": ("search-empty.html", 200),
            base + "/manga-list/hot-manga": ("hot.html", 200),
            base + "/manga-list/hot-manga?page=2": ("hot-page-2.html", 200),
            base + "/manga-list/new-manga": ("new.html", 200),
            base + "/manga-list/new-manga?page=2": ("new-page-2.html", 200),
            base + "/manga/one-piece": ("detail.html", 200),
            base + "/manga/love-algebra": ("detail-short.html", 200),
            base + "/manga/zzzz-mangacarta-no-such-title": ("detail-missing.html", 404),
            base + "/api/manga/one-piece/chapters?limit=-1": ("chapters.json", 200),
            base + "/api/manga/love-algebra/chapters?limit=-1": ("chapters-short.json", 200),
            base + "/manga/one-piece/chapter-1201": ("chapter.html", 200),
            base + "/manga/one-piece/chapter-1200-5": ("chapter-decimal.html", 200)
        ]
        return routes[url]
    }
}

private struct MangaGokuResolver: HostNameResolving {
    func addresses(for host: String) async throws -> [String] { ["93.184.216.34"] }
}

private final class MangaGokuHost: ExtensionSourceHosting {
    let transport = MangaGokuTransport()
    func capabilities(for declaration: SourceDeclaration, operation: SourceOperation,
                      invocationID: UUID) -> [ExtensionHostCapability] {
        let client = HostHTTPClient(sourceID: declaration.qualifiedId,
                                    allowedOrigins: declaration.network.httpOrigins,
                                    transport: transport, resolver: MangaGokuResolver())
        return [HostHTTPJSCapability(client: client)]
    }
}

@MainActor
final class MangaGokuEngineTests: XCTestCase {
    private var host: MangaGokuHost!
    private var source: ExtensionSource!
    private var sourceJSON: [String: Any]!
    private let sourceID = "77777777-7777-4777-8777-777777777777:mangagoku"

    override func setUpWithError() throws {
        try super.setUpWithError()
        host = MangaGokuHost()
        let index = try MangaGokuFixture.object("index.json")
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
        return ExtensionSource(declaration: value, script: try MangaGokuFixture.text("engine.js"), isNSFW: false,
                               lifecycle: lifecycle, host: host, declaresAdultTitles: true, showAdultContent: { showAdult })
    }

    private func invoke(_ operation: SourceOperation, _ request: [String: Any],
                        declaration value: SourceDeclaration? = nil) async throws -> [String: Any] {
        let selected = value ?? source.declaration
        let runtime = ExtensionRuntime(bundleScript: try MangaGokuFixture.text("engine.js"), declaration: selected,
                                       capabilities: host.capabilities(for: selected, operation: operation, invocationID: UUID()))
        let result = try await runtime.invoke(operation, request: request)
        return try XCTUnwrap(result as? [String: Any])
    }

    private func page(_ operation: SourceOperation, cursor: String? = nil, query: String = "",
                      limit: Int = 2) async throws -> [String: Any] {
        var request: [String: Any] = ["page": ["cursor": cursor.map { $0 as Any } ?? NSNull(), "limit": limit]]
        if operation == .search { request["query"] = query }
        return try await invoke(operation, request)
    }

    private func expectInvocationError(_ code: ExtensionHostErrorCode, operation: SourceOperation,
                                       request: [String: Any], declaration value: SourceDeclaration? = nil,
                                       file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await invoke(operation, request, declaration: value)
            XCTFail("Expected \(code.rawValue) for \(operation)", file: file, line: line)
        } catch let error as ExtensionInvocationError {
            XCTAssertEqual(error.code, code, file: file, line: line)
        } catch { XCTFail("Unexpected error: \(error)", file: file, line: line) }
    }

    // MARK: - Declaration and provenance

    func testIndexPinsEngineAndExactSourcePolicy() throws {
        let data = try MangaGokuFixture.data("index.json")
        let result = RepositoryIndexValidator.validate(json: data, indexURL: try XCTUnwrap(URL(string: "https://example.test/index.json")))
        guard case .success = result else { return XCTFail("Index rejected: \(result)") }
        let root = try MangaGokuFixture.object("index.json")
        let bundle = try XCTUnwrap((root["bundles"] as? [[String: Any]])?.first)
        XCTAssertEqual(bundle["id"] as? String, "mangagoku")
        XCTAssertEqual(bundle["version"] as? Int, 3)
        XCTAssertEqual(bundle["scriptSHA256"] as? String, try MangaGokuFixture.digest(MangaGokuFixture.data("engine.js")))
        XCTAssertEqual(source.declaration.engine, "mangaGoku")
        XCTAssertEqual(source.declaration.adult, .mixed)
        XCTAssertEqual(source.declaration.languages.tags, ["en"])
        XCTAssertEqual(source.declaration.network.httpOrigins, [MangaGokuFixture.base])
        XCTAssertEqual(source.declaration.network.browserOrigins, [MangaGokuFixture.base])
        XCTAssertEqual(source.declaration.network.assetOrigins, MangaGokuFixture.imageHosts)
        XCTAssertFalse(source.declaration.network.openAssetOrigins)
        XCTAssertNil(source.declaration.network.imageLoadReports)
        let referer = try XCTUnwrap(source.declaration.network.imageReferer)
        XCTAssertEqual(referer.origin, MangaGokuFixture.base)
        XCTAssertEqual(referer.destinations, MangaGokuFixture.imageHosts)
        XCTAssertTrue(referer.covers)
        let api = try XCTUnwrap(sourceJSON["hostAPI"] as? [String: String])
        XCTAssertEqual(api, ["minimum": "1.7", "maximumExclusive": "2.0"])
        XCTAssertFalse(source.declaration.capabilities.supports(.latestUpdates))
        let config = try XCTUnwrap(sourceJSON["configuration"] as? [String: Any])
        XCTAssertEqual(config["assetOrigins"] as? [String], source.declaration.network.assetOrigins)
        XCTAssertEqual(config["baseURL"] as? String, MangaGokuFixture.base)
    }

    func testRepositoryAppendPreservesEveryPublishedBundle() throws {
        let previous = try MangaGokuFixture.object("previous-index.json")
        let proposed = try MangaGokuFixture.object("repository-index.json")
        let old = try XCTUnwrap(previous["bundles"] as? [[String: Any]])
        let new = try XCTUnwrap(proposed["bundles"] as? [[String: Any]])
        XCTAssertEqual(new.count, old.count + 1)
        XCTAssertEqual(NSArray(array: Array(new.dropLast())), NSArray(array: old))
        let fixture = try MangaGokuFixture.object("index.json")
        XCTAssertEqual(new.last as NSDictionary?, (fixture["bundles"] as? [[String: Any]])?.first as NSDictionary?)
        XCTAssertEqual(proposed["name"] as? String, previous["name"] as? String)
        let result = RepositoryIndexValidator.validate(json: try MangaGokuFixture.data("repository-index.json"),
                                                       indexURL: try XCTUnwrap(URL(string: "https://example.test/index.json")))
        guard case .success = result else { return XCTFail("Proposed repository index rejected: \(result)") }
    }

    func testRecordedResponsesMatchCaptureChecksums() throws {
        let provenance = try MangaGokuFixture.object("provenance.json")
        let responses = try XCTUnwrap(provenance["responses"] as? [[String: Any]])
        XCTAssertGreaterThanOrEqual(responses.count, 16)
        for response in responses {
            let file = try XCTUnwrap(response["file"] as? String)
            XCTAssertEqual(response["sha256"] as? String, try MangaGokuFixture.digest(MangaGokuFixture.data(file)), file)
            XCTAssertTrue((response["url"] as? String)?.hasPrefix(MangaGokuFixture.base + "/") == true, file)
        }
    }

    // MARK: - Feeds

    func testRealSearchParsesTitlesCoversAndQualifiedIdentity() async throws {
        let values = try await source.search(title: "one piece", limit: 20, offset: 0)
        XCTAssertEqual(values.count, 10)
        XCTAssertEqual(values.first?.id, MangaGokuFixture.listing)
        XCTAssertEqual(values.first?.title, "One Piece")
        XCTAssertEqual(values.first?.coverURL?.absoluteString, MangaGokuFixture.r1 + "/thumb/one-piece.webp")
        XCTAssertTrue(values.allSatisfy { $0.sourceId == sourceID })
        XCTAssertTrue(values.allSatisfy { $0.contentRating == nil })
        let calls = await host.transport.recorded()
        XCTAssertEqual(calls.first?.url, MangaGokuFixture.base + "/search?q=one%20piece")
        XCTAssertTrue(calls.allSatisfy { $0.method == "GET" && $0.referer == nil && $0.cookie == nil })
    }

    func testSearchFollowsSitePagesAndCapturedEmptySearchEnds() async throws {
        let first = try await page(.search, query: "love", limit: 50)
        let firstItems = try XCTUnwrap(first["items"] as? [[String: Any]])
        XCTAssertEqual(firstItems.count, 28)
        XCTAssertEqual(firstItems.first?["id"] as? String, "love")
        let cursor = try XCTUnwrap(first["nextCursor"] as? String)
        let second = try await page(.search, cursor: cursor, query: "love", limit: 50)
        let secondItems = try XCTUnwrap(second["items"] as? [[String: Any]])
        XCTAssertEqual(secondItems.count, 28)
        XCTAssertEqual(secondItems.first?["id"] as? String, "love-letter-of-flowers")
        XCTAssertTrue(Set(firstItems.compactMap { $0["id"] as? String })
            .isDisjoint(with: Set(secondItems.compactMap { $0["id"] as? String })))
        let empty = try await page(.search, query: "zzzzmangacartanoresult")
        XCTAssertEqual((empty["items"] as? [Any])?.count, 0)
        XCTAssertEqual(empty["exhausted"] as? Bool, true)
        XCTAssertTrue(empty["nextCursor"] is NSNull)
        let urls = await host.transport.recorded().map(\.url)
        XCTAssertEqual(urls, [MangaGokuFixture.base + "/search?q=love", MangaGokuFixture.base + "/search?q=love&page=2",
                              MangaGokuFixture.base + "/search?q=zzzzmangacartanoresult"])
    }

    /// The site echoes the query in `<title>`, before the real marker.
    func testSearchForAPageNumberReadsTheMarkerNotTheEchoedQuery() async throws {
        func echoing(_ name: String) throws -> String {
            try MangaGokuFixture.text(name).replacingOccurrences(of: "Search Results for love", with: "Search Results for Page 5")
                .replacingOccurrences(of: "\u{201C}love\u{201D}", with: "\u{201C}Page 5\u{201D}")
                .replacingOccurrences(of: "value=\"love\"", with: "value=\"Page 5\"")
        }
        let one = try echoing("search-love.html"), two = try echoing("search-love-page-2.html")
        XCTAssertTrue(one.contains("<title>Search Results for Page 5</title>"))
        XCTAssertTrue(two.contains("<title>Search Results for Page 5 - Page 2</title>"))
        await host.transport.set(MangaGokuFixture.base + "/search?q=Page%205", body: one)
        await host.transport.set(MangaGokuFixture.base + "/search?q=Page%205&page=2", body: two)
        do {
            let first = try await page(.search, query: "Page 5", limit: 50)
            XCTAssertEqual((first["items"] as? [Any])?.count, 28)
            let cursor = try XCTUnwrap(first["nextCursor"] as? String)
            let second = try await page(.search, cursor: cursor, query: "Page 5", limit: 50)
            XCTAssertEqual((second["items"] as? [Any])?.count, 28)
        } catch { XCTFail("A query that looks like the page marker must still search: \(error)") }
    }

    func testPopularAndNewTitlesUseDistinctFeedsAndPageTwo() async throws {
        let hot = try await source.popular(limit: 24, offset: 0)
        let hotTwo = try await source.popular(limit: 24, offset: 24)
        let new = try await source.newTitles(limit: 24, offset: 0)
        let newTwo = try await source.newTitles(limit: 24, offset: 24)
        XCTAssertEqual(hot.count, 24)
        XCTAssertEqual(hot.prefix(2).map(\.id), ["martial-peak", "tales-of-demons-and-gods"])
        XCTAssertEqual(hotTwo.first?.id, "hajime-no-ippo")
        XCTAssertEqual(new.first?.id, "good-luck-bread-crocodile")
        XCTAssertEqual(new.first?.title, "Good Luck, Bread Crocodile!")
        XCTAssertEqual(newTwo.first?.id, "very-very-scaredy-bad-party-night")
        XCTAssertTrue(Set(hot.map(\.id)).isDisjoint(with: Set(hotTwo.map(\.id))))
        let urls = await host.transport.recorded().map(\.url)
        XCTAssertEqual(urls, [MangaGokuFixture.base + "/manga-list/hot-manga", MangaGokuFixture.base + "/manga-list/hot-manga?page=2",
                              MangaGokuFixture.base + "/manga-list/new-manga", MangaGokuFixture.base + "/manga-list/new-manga?page=2"])
    }

    func testInstallDisclosureListsEveryImageHost() throws {
        let copy = RepositorySettingsViewModel.ageConfirmationCopy(for: AdultInstallAcknowledgement(
            sourceName: source.name, repositoryName: "Repo", classification: source.declaration.adult,
            imageReferer: source.declaration.network.imageReferer))
        XCTAssertTrue(copy.contains("when loading pages and covers from its declared image hosts"))
        XCTAssertTrue(copy.contains("Website address: \(MangaGokuFixture.referer). "
            + "Image hosts: \(MangaGokuFixture.imageHosts.joined(separator: ", "))."))
        XCTAssertTrue(copy.contains("mixed adult and general content"))
    }

    // MARK: - Covers

    func testCapturedCoversOnEveryDeclaredHostCarryTheRootReferer() async throws {
        var values = try await source.popular(limit: 24, offset: 0)
        values += try await source.popular(limit: 24, offset: 24)
        values += try await source.search(title: "one piece", limit: 20, offset: 0)
        XCTAssertEqual(values.count, 58)
        let covers = values.compactMap(\.coverURL)
        XCTAssertEqual(covers.count, values.count)
        XCTAssertEqual(values.first { $0.id == "kimetsu-no-yaiba" }?.coverURL?.absoluteString,
                       "https://imgs-2.2xstorage.com/thumb/kimetsu-no-yaiba.webp")
        XCTAssertEqual(Set(covers.compactMap { HostURLPolicy.canonicalOrigin(for: $0) }), Set(MangaGokuFixture.imageHosts))

        let registry = SourceRegistry(sources: [source], defaults: makeTestDefaults("MangaGokuCovers"))
        let policy = try XCTUnwrap(registry.coverImagePolicy(for: values.first?.sourceId))
        XCTAssertEqual(policy.sourceID.rawValue, sourceID)
        XCTAssertTrue(covers.allSatisfy { policy.referer(for: $0) == MangaGokuFixture.referer })
        XCTAssertNil(registry.coverImagePolicy(for: "other:mangagoku"))
    }

    func testCoverLoadsSendTheRootRefererOnlyToDeclaredHosts() async throws {
        let registry = SourceRegistry(sources: [source], defaults: makeTestDefaults("MangaGokuCoverLoads"))
        let policy = try XCTUnwrap(registry.coverImagePolicy(for: sourceID))
        let fetcher = RefererRequestFetcher()
        let cache = ImageCache(directory: makeTestDirectory("MangaGokuCoverLoads").appendingPathComponent(UUID().uuidString),
                               resolver: PublicImageResolver(), sessionFetcher: fetcher)
        let others = ["https://img-r3.2xstorage.com", "https://2xstorage.com", "https://storage2.waitst.com",
                      "https://waitst.com", "https://storage4.waitst.com.evil.test", "https://storage4.waitst.com:444",
                      MangaGokuFixture.base]
        for host in MangaGokuFixture.imageHosts + others {
            let url = try XCTUnwrap(URL(string: host + "/thumb/title.webp"))
            let image = await cache.loadImage(for: url, pagePolicy: policy)
            XCTAssertNotNil(image, host)
        }
        let requests = await fetcher.requests
        let expected = [String?](repeating: MangaGokuFixture.referer, count: MangaGokuFixture.imageHosts.count)
            + [String?](repeating: nil, count: others.count)
        XCTAssertEqual(requests.map { $0.value(forHTTPHeaderField: "Referer") }, expected)
        XCTAssertTrue(requests.allSatisfy { !$0.httpShouldHandleCookies && $0.value(forHTTPHeaderField: "Cookie") == nil })
    }

    func testRequestedLimitPagingAcrossShortSitePagesHasNoGaps() async throws {
        await host.transport.set(MangaGokuFixture.base + "/search?q=a%20%26%20b",
                                 body: MangaGokuFixture.feed(["one", "two", "three"]))
        await host.transport.set(MangaGokuFixture.base + "/search?q=a%20%26%20b&page=2",
                                 body: MangaGokuFixture.feed(["four", "five"], page: 2))
        await host.transport.set(MangaGokuFixture.base + "/search?q=a%20%26%20b&page=3", body: MangaGokuFixture.feed([], page: 3))
        let first = try await source.search(title: "a & b", limit: 2, offset: 0)
        let second = try await source.search(title: "a & b", limit: 2, offset: 2)
        let third = try await source.search(title: "a & b", limit: 2, offset: 4)
        let end = try await source.search(title: "a & b", limit: 2, offset: 6)
        XCTAssertEqual(first.map(\.id), ["one", "two"])
        XCTAssertEqual(second.map(\.id), ["three"])
        XCTAssertEqual(third.map(\.id), ["four", "five"])
        XCTAssertTrue(end.isEmpty)
    }

    func testLastDeclaredListingPageEndsWithoutAnotherRequest() async throws {
        await host.transport.set(MangaGokuFixture.base + "/manga-list/new-manga", body: MangaGokuFixture.feed(["one", "two"], last: 1))
        let first = try await page(.newTitles, limit: 5)
        XCTAssertEqual((first["items"] as? [Any])?.count, 2)
        XCTAssertEqual(first["exhausted"] as? Bool, true)
        XCTAssertTrue(first["nextCursor"] is NSNull)
        await host.transport.set(MangaGokuFixture.base + "/manga-list/hot-manga", body: MangaGokuFixture.feed(["one", "two"], last: 2))
        let open = try await page(.popular, limit: 5)
        XCTAssertEqual(open["exhausted"] as? Bool, false)
        XCTAssertTrue(open["nextCursor"] is String)
        let calls = await host.transport.recorded()
        XCTAssertEqual(calls.count, 2)
    }

    /// A later page's `<title>` says "- Page 2" without the total; only the marker carries it.
    func testLaterPageThatIsTheLastEndsWithoutAnotherRequest() async throws {
        let captured = try MangaGokuFixture.text("hot-page-2.html")
        let marker = "Page <!-- -->2<!-- --> / <!-- -->4123</span>"
        XCTAssertTrue(captured.contains("- Page 2 | MangaGoku</title>"))
        XCTAssertTrue(captured.contains(marker))
        await host.transport.set(MangaGokuFixture.base + "/manga-list/hot-manga?page=2",
                                 body: captured.replacingOccurrences(of: marker, with: "Page <!-- -->2<!-- --> / <!-- -->2</span>"))
        let first = try await page(.popular, limit: 50)
        let cursor = try XCTUnwrap(first["nextCursor"] as? String)
        let last = try await page(.popular, cursor: cursor, limit: 50)
        XCTAssertEqual((last["items"] as? [Any])?.count, 24)
        XCTAssertEqual(last["exhausted"] as? Bool, true)
        XCTAssertTrue(last["nextCursor"] is NSNull)
        let urls = await host.transport.recorded().map(\.url)
        XCTAssertEqual(urls, [MangaGokuFixture.base + "/manga-list/hot-manga", MangaGokuFixture.base + "/manga-list/hot-manga?page=2"])
    }

    func testCapturedLaterPage404EndsFeedButFirstPage404IsHTTP() async throws {
        await host.transport.set(MangaGokuFixture.base + "/manga-list/hot-manga", body: MangaGokuFixture.feed(["only"]))
        await host.transport.set(MangaGokuFixture.base + "/manga-list/hot-manga?page=2",
                                 body: try MangaGokuFixture.text("hot-beyond.html"), status: 404)
        let first = try await page(.popular)
        let cursor = try XCTUnwrap(first["nextCursor"] as? String)
        do {
            let last = try await page(.popular, cursor: cursor)
            XCTAssertEqual(last["exhausted"] as? Bool, true)
            XCTAssertTrue(last["nextCursor"] is NSNull)
            XCTAssertEqual((last["items"] as? [Any])?.count, 0)
        } catch { XCTFail("A later-page 404 must end the feed: \(error)") }
        await host.transport.set(MangaGokuFixture.base + "/manga-list/new-manga", status: 404)
        do {
            _ = try await source.newTitles(limit: 2, offset: 0)
            XCTFail("First-page 404 accepted")
        } catch let error as ExtensionSourceError { XCTAssertEqual(error, .http(status: 404)) }
    }

    func testMissingOrMismatchedPageMarkerFailsInsteadOfReadingEmpty() async throws {
        await host.transport.set(MangaGokuFixture.base + "/manga-list/hot-manga", body: "<div class=\"grid\"></div>")
        await expectInvocationError(.invalidResponse, operation: .popular, request: ["page": ["limit": 2, "cursor": NSNull()]])
        await host.transport.set(MangaGokuFixture.base + "/manga-list/new-manga", body: MangaGokuFixture.feed(["one", "two", "three"]))
        await host.transport.set(MangaGokuFixture.base + "/manga-list/new-manga?page=2", body: MangaGokuFixture.feed(["one"], page: 1))
        let first = try await page(.newTitles, limit: 3)
        let cursor = try XCTUnwrap(first["nextCursor"] as? String)
        await expectInvocationError(.invalidResponse, operation: .newTitles, request: ["page": ["limit": 3, "cursor": cursor]])
    }

    func testEntitiesScriptsAndCommentsInCards() async throws {
        let body = "<span>Page 1</span><!-- " + MangaGokuFixture.card("commented") + " -->"
            + "<script>document.write('\(MangaGokuFixture.card("scripted"))')</script>"
            + MangaGokuFixture.card("entity", title: "A &amp; B &#x27; &#9825; &lt;Kind&gt;")
            + "<h3><a href=\"/manga/entity\">Duplicate</a></h3><h3><a href=\"/genre/action\">Action</a></h3>"
            + "<h3><a href=\"/manga/one/chapter-1\">Chapter</a></h3>"
        await host.transport.set(MangaGokuFixture.base + "/manga-list/hot-manga", body: body)
        let values = try await source.popular(limit: 20, offset: 0)
        XCTAssertEqual(values.map(\.id), ["entity"])
        XCTAssertEqual(values.first?.title, "A & B ' ♡ <Kind>")
        XCTAssertEqual(values.first?.coverURL?.absoluteString, MangaGokuFixture.r1 + "/thumb/entity.webp")
    }

    func testLookalikeAndOffListCoverHostsAreNeverReturned() async throws {
        let body = "<span>Page 1</span>"
            + MangaGokuFixture.card("lookalike", cover: "https://img-r1.2xstorage.com.evil.test/thumb/x.webp")
            + MangaGokuFixture.card("userinfo", cover: "https://img-r1.2xstorage.com@evil.test/thumb/x.webp")
            + MangaGokuFixture.card("plain", cover: "http://img-r1.2xstorage.com/thumb/x.webp")
            + MangaGokuFixture.card("other", cover: "https://other.test/thumb/x.webp")
            + MangaGokuFixture.card("sibling", cover: "https://img-r3.2xstorage.com/thumb/x.webp")
            + MangaGokuFixture.card("parent", cover: "https://waitst.com/thumb/x.webp")
        await host.transport.set(MangaGokuFixture.base + "/search?q=hosts", body: body)
        let values = try await source.search(title: "hosts", limit: 20, offset: 0)
        XCTAssertEqual(values.map(\.id), ["lookalike", "userinfo", "plain", "other", "sibling", "parent"])
        XCTAssertTrue(values.allSatisfy { $0.coverURL == nil })
    }

    func testRateLimitRetainsRetryAfterAndServerFailureStatus() async throws {
        await host.transport.set(MangaGokuFixture.base + "/manga-list/hot-manga", status: 429, headers: ["Retry-After": "37"])
        do {
            _ = try await source.popular(limit: 2, offset: 0)
            XCTFail("429 accepted")
        } catch let error as ExtensionSourceError { XCTAssertEqual(error, .rateLimited(retryAfterSeconds: 37)) }
        await host.transport.set(MangaGokuFixture.base + "/manga-list/new-manga", status: 503)
        do {
            _ = try await source.newTitles(limit: 2, offset: 0)
            XCTFail("503 accepted")
        } catch let error as ExtensionSourceError { XCTAssertEqual(error, .http(status: 503)) }
    }

    func testCursorIsBoundToQueryOperationAndChecksum() async throws {
        await host.transport.set(MangaGokuFixture.base + "/search?q=cursor", body: MangaGokuFixture.feed(["one", "two", "three"]))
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

    // MARK: - Detail

    func testRealDetailParsesBookRecord() async throws {
        let value = try await source.mangaDetail(id: MangaGokuFixture.listing)
        XCTAssertEqual(value.authors, ["Eiichirou Oda"])
        XCTAssertEqual(value.status, "ongoing")
        XCTAssertNil(value.year)   // the page's dates are when the record was added
        XCTAssertTrue(value.description.hasPrefix("As a child, Monkey D. Luffy"))
        XCTAssertTrue(value.description.hasSuffix("*Source: VIZ Media, Vol. 1*"))
        XCTAssertEqual(value.tags.map(\.name), ["Comedy", "Supernatural", "Drama", "Fantasy", "Action", "Adventure", "Tragedy"])
        XCTAssertNil(value.contentRating)
        let short = try await source.mangaDetail(id: "love-algebra")
        XCTAssertEqual(short.authors, ["Euaeng"])
        XCTAssertEqual(short.tags.map(\.name), ["Romance"])
        XCTAssertTrue(short.description.hasPrefix("I ran into my first love"))
    }

    func testDetailRequiresThisTitlesBookRecord() async throws {
        let id = "record"
        let url = MangaGokuFixture.base + "/manga/" + id
        for body in ["<h1>Title</h1>", MangaGokuFixture.book("someone-else"),
                     "<!-- " + MangaGokuFixture.book(id) + " -->",
                     "<script type=\"application/ld+json\">{not json</script>",
                     MangaGokuFixture.book(id) + MangaGokuFixture.book(id)] {
            await host.transport.set(url, body: body)
            await expectInvocationError(.invalidResponse, operation: .detail, request: ["listingId": id])
        }
        await host.transport.set(url, body: "<script type=\"application/ld+json\">{not json</script>" + MangaGokuFixture.book(id))
        let value = try await source.mangaDetail(id: id)
        XCTAssertEqual(value.authors, ["Writer"])
        XCTAssertEqual(value.description, "A &amp; B") // JSON-LD strings are data, not HTML.
        await host.transport.set(url, status: 404)
        do {
            _ = try await source.mangaDetail(id: id)
            XCTFail("Detail 404 accepted")
        } catch let error as ExtensionSourceError { XCTAssertEqual(error, .http(status: 404)) }
    }

    func testCapturedMissingTitleIsHTTP404() async throws {
        do {
            _ = try await source.mangaDetail(id: "zzzz-mangacarta-no-such-title")
            XCTFail("Missing title accepted")
        } catch let error as ExtensionSourceError { XCTAssertEqual(error, .http(status: 404)) }
    }

    func testOnlyExplicitGenreEvidenceProducesRatings() async throws {
        let cases: [(String, [String], String?)] = [
            ("unknown", ["Action", "Yuri", "Doujinshi"], nil), ("ecchi", ["Ecchi"], "suggestive"),
            ("mature", ["Mature"], "suggestive"), ("adult", ["Adult"], "erotica"), ("erotica", ["Erotica"], "erotica"),
            ("smut", ["Smut"], "erotica"), ("bdsm", ["Sm_bdsm"], "erotica"), ("hentai", ["Romance", "Hentai"], "pornographic"),
            ("porn", ["Pornographic", "Ecchi"], "pornographic")
        ]
        for (id, genres, expected) in cases {
            await host.transport.set(MangaGokuFixture.base + "/manga/" + id, body: MangaGokuFixture.book(id, genres: genres))
            let detail = try await source.mangaDetail(id: id)
            XCTAssertEqual(detail.contentRating, expected, id)
        }
    }

    func testMixedDiscoveryHidesUnratedCardsWhenSwitchIsOff() async throws {
        let filtered = try makeSource(sourceJSON, showAdult: false)
        let hidden = try await filtered.search(title: "one piece", limit: 20, offset: 0)
        XCTAssertTrue(hidden.isEmpty)
        let all = try await source.search(title: "one piece", limit: 20, offset: 0)
        XCTAssertEqual(all.count, 10)
        let detail = try await filtered.mangaDetail(id: MangaGokuFixture.listing)
        XCTAssertFalse(detail.description.isEmpty) // Direct/library access remains available under ADR-0022 A6.
    }

    // MARK: - Chapters

    func testRealChaptersUseAPIOrderNumbersAndUTCDates() async throws {
        let values = try await source.chapters(mangaId: MangaGokuFixture.listing)
        XCTAssertEqual(values.count, 1388)
        XCTAssertEqual(values.first?.id, MangaGokuFixture.chapter)
        XCTAssertEqual(values.first?.number, "1201")
        XCTAssertEqual(values.first?.title, "Chapter 1201")
        XCTAssertEqual(values.first?.date, ISO8601DateFormatter().date(from: "2026-12-03T11:18:54Z"))
        XCTAssertEqual(values[1].id, "one-piece/chapter-1200-5")
        XCTAssertEqual(values[1].number, "1200.5")
        XCTAssertEqual(values[1].title, "Chapter 1200.5: SBS 116")
        XCTAssertEqual(values.last?.id, "one-piece/chapter-0")
        XCTAssertEqual(values.last?.number, "0")
        XCTAssertEqual(Set(values.map(\.id)).count, values.count)
        XCTAssertTrue(values.allSatisfy { $0.id.hasPrefix("one-piece/chapter-") && $0.groups == nil })
        let short = try await source.chapters(mangaId: "love-algebra")
        XCTAssertEqual(short.map(\.number), (1...9).reversed().map(String.init))
        let urls = await host.transport.recorded().map(\.url)
        XCTAssertEqual(urls, [MangaGokuFixture.base + "/api/manga/one-piece/chapters?limit=-1",
                              MangaGokuFixture.base + "/api/manga/love-algebra/chapters?limit=-1"])
    }

    func testChapterListRowsAreValidatedAndBadEnvelopesFail() async throws {
        let url = MangaGokuFixture.base + "/api/manga/rows/chapters?limit=-1"
        let rows = """
        {"success":true,"data":{"chapters":[
        {"chapter_name":"Chapter 3","chapter_slug":"chapter-3","chapter_num":3,"updated_at":"2026-01-02 03:04:05"},
        {"chapter_name":"Chapter 3 again","chapter_slug":"chapter-3","chapter_num":3},
        {"chapter_name":"Traversal","chapter_slug":"chapter-../x","chapter_num":2},
        {"chapter_name":"Elsewhere","chapter_slug":"../other/chapter-1","chapter_num":1},
        {"chapter_name":"","chapter_slug":"chapter-1-5","chapter_num":-1,"updated_at":"yesterday"},
        {"chapter_name":"Chapter 1","chapter_slug":"chapter-1","chapter_num":"1"}]}}
        """
        await host.transport.set(url, body: rows)
        let values = try await source.chapters(mangaId: "rows")
        XCTAssertEqual(values.map(\.id), ["rows/chapter-3", "rows/chapter-1-5", "rows/chapter-1"])
        XCTAssertEqual(values.first?.date, ISO8601DateFormatter().date(from: "2026-01-02T03:04:05Z"))
        XCTAssertEqual(values[1].title, "chapter-1-5")
        XCTAssertNil(values[1].date)
        XCTAssertEqual(values.map(\.number), ["3", "?", "?"])
        for body in ["<html>challenge</html>", "{\"success\":false,\"data\":{\"chapters\":[]}}",
                     "{\"success\":true,\"data\":{}}", "{\"success\":true,\"data\":{\"chapters\":{}}}"] {
            await host.transport.set(url, body: body)
            await expectInvocationError(.invalidResponse, operation: .chapters, request: ["listingId": "rows"])
        }
        await host.transport.set(url, status: 404)
        do {
            _ = try await source.chapters(mangaId: "rows")
            XCTFail("Chapter-list 404 accepted")
        } catch let error as ExtensionSourceError { XCTAssertEqual(error, .http(status: 404)) }
    }

    // MARK: - Pages

    func testRealPagesKeepDocumentOrderAndCarryOnlyTheRootReferer() async throws {
        let value = try await invoke(.pages, ["chapterId": MangaGokuFixture.chapter, "quality": "original"])
        let validator = ExtensionDomainValidator(assetOrigins: source.declaration.network.assetOrigins)
        let pages = try validator.validatePages(value).value
        XCTAssertEqual(pages.map { $0.url.absoluteString }, (0..<17).map { MangaGokuFixture.r1 + "/one-piece/1201/\($0).webp" })
        let raw = try XCTUnwrap(value["items"] as? [[String: Any]])
        XCTAssertTrue(raw.allSatisfy { ($0["headers"] as? [String: String])?.isEmpty == true })
        let adapted = try await source.pageURLs(chapterId: MangaGokuFixture.chapter, preferDataSaver: true)
        XCTAssertEqual(adapted, pages.map(\.url))
        let policy = try XCTUnwrap(source.pageImagePolicy)
        XCTAssertTrue(adapted.allSatisfy { policy.referer(for: $0) == MangaGokuFixture.referer })
        XCTAssertNil(policy.referer(for: try XCTUnwrap(URL(string: "https://img-r3.2xstorage.com/one-piece/1201/0.webp"))))
        let decimal = try await source.pageURLs(chapterId: "one-piece/chapter-1200-5", preferDataSaver: false)
        XCTAssertEqual(decimal.map(\.absoluteString), (0..<17).map { MangaGokuFixture.r1 + "/one-piece/1200.5/\($0).webp" })
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.allSatisfy { $0.referer == nil && $0.cookie == nil })
    }

    func testPagesIgnoreCoversSiteArtCommentsAndScripts() async throws {
        let html = """
        <img src="/images/goku/logo-header.webp"><img src="\(MangaGokuFixture.r2)/thumb/one-piece.webp">
        <!-- <img src="\(MangaGokuFixture.r1)/one-piece/1201/99.webp"> -->
        <script>var x='<img src="\(MangaGokuFixture.r1)/one-piece/1201/98.webp">';</script>
        <img alt="p1" src="\(MangaGokuFixture.r2)/one-piece/1201/0.webp"><img src="\(MangaGokuFixture.r1)/other-title/1201/0.webp">
        <img src='\(MangaGokuFixture.r1)/one-piece/1201/1.jpg'>
        """
        await host.transport.set(MangaGokuFixture.base + "/manga/" + MangaGokuFixture.chapter, body: html)
        let pages = try await source.pageURLs(chapterId: MangaGokuFixture.chapter, preferDataSaver: false)
        XCTAssertEqual(pages.map(\.absoluteString), [MangaGokuFixture.r2 + "/one-piece/1201/0.webp",
                                                     MangaGokuFixture.r1 + "/one-piece/1201/1.jpg"])
    }

    func testMissingOrOffListPageImagesFailWholeChapter() async throws {
        let url = MangaGokuFixture.base + "/manga/" + MangaGokuFixture.chapter
        let good = "<img src=\"\(MangaGokuFixture.r1)/one-piece/1201/0.webp\">"
        for body in ["", "<img src=\"\(MangaGokuFixture.r1)/thumb/one-piece.webp\">",
                     good + "<img src=\"https://img-r3.2xstorage.com/one-piece/1201/1.webp\">",
                     good + "<img src=\"https://img-r1.2xstorage.com.evil.test/one-piece/1201/1.webp\">",
                     good + "<img src=\"http://img-r1.2xstorage.com/one-piece/1201/1.webp\">"] {
            await host.transport.set(url, body: body)
            await expectInvocationError(.invalidResponse, operation: .pages,
                                        request: ["chapterId": MangaGokuFixture.chapter, "quality": "original"])
        }
        await host.transport.set(url, status: 404)
        do {
            _ = try await source.pageURLs(chapterId: MangaGokuFixture.chapter, preferDataSaver: false)
            XCTFail("Reader 404 accepted")
        } catch let error as ExtensionSourceError { XCTAssertEqual(error, .http(status: 404)) }
    }

    func testHostAssetValidatorStillRefusesBroadenedConfiguration() async throws {
        var object = try XCTUnwrap(sourceJSON)
        var config = try XCTUnwrap(object["configuration"] as? [String: Any])
        config["assetOrigins"] = ["https://other.test"]
        object["configuration"] = config
        let modified = try makeSource(object)
        await host.transport.set(MangaGokuFixture.base + "/manga/" + MangaGokuFixture.chapter,
                                 body: "<img src=\"https://other.test/one-piece/1201/0.webp\">")
        do {
            _ = try await modified.pageURLs(chapterId: MangaGokuFixture.chapter, preferDataSaver: false)
            XCTFail("Host accepted undeclared image")
        } catch let error as ExtensionSourceError { XCTAssertEqual(error, .invocation(.invalidResponse)) }
    }

    // MARK: - Identity, configuration and versions

    func testWebURLIsTheTitlePage() async throws {
        let url = try await source.webURL(forManga: "the-cool-quiet-hero-will-reluctantly-get-swept-away-with-the-mood_39754")
        XCTAssertEqual(url?.absoluteString,
                       MangaGokuFixture.base + "/manga/the-cool-quiet-hero-will-reluctantly-get-swept-away-with-the-mood_39754")
    }

    func testTraversalAndInvalidIDsFailBeforeHTTP() async throws {
        for id in ["../bad", "a/b", "https://evil.test/foo", "foo%2fbar", "foo.bar", "foo?x", "foo#x", "-lead", "", "foo bar"] {
            await expectInvocationError(.invalidRequest, operation: .webURL, request: ["listingId": id])
            await expectInvocationError(.invalidRequest, operation: .chapters, request: ["listingId": id])
        }
        for id in ["chapter-1", "one-piece", "one-piece/../chapter-1", "one-piece/chapter-1/extra", "one-piece/chapter-1.5",
                   "one-piece/page-1", "../x/chapter-1", "one-piece/chapter-1?x"] {
            await expectInvocationError(.invalidRequest, operation: .pages, request: ["chapterId": id, "quality": "original"])
        }
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.isEmpty)
    }

    func testMissingConfigurationFailsBeforeTransport() async throws {
        var object = try XCTUnwrap(sourceJSON)
        object["configuration"] = ["baseURL": MangaGokuFixture.base]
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

    func testCoverRefererNeedsItsExplicitMinimum() throws {
        var object = try XCTUnwrap(sourceJSON)
        object["hostAPI"] = ["minimum": "1.6", "maximumExclusive": "2.0"]
        let refused = SourceDeclarationValidator.validate(json: try JSONSerialization.data(withJSONObject: object),
                                                          qualifiedId: QualifiedSourceID(rawValue: sourceID))
        guard case .failure(let error) = refused else { return XCTFail("Cover Referer accepted below Host API 1.7") }
        XCTAssertEqual(error, .featureRequiresHostAPIVersion(
            feature: "network.imageReferer.covers (including its explicit minimum)",
            minimum: HostAPIVersion(major: 1, minor: 7), selected: HostAPIVersion(major: 1, minor: 6)))
        // The cover opt-in is the only reason: the same page Referer is valid at 1.6.
        var network = try XCTUnwrap(object["network"] as? [String: Any])
        var referer = try XCTUnwrap(network["imageReferer"] as? [String: Any])
        referer["covers"] = nil
        network["imageReferer"] = referer
        object["network"] = network
        XCTAssertEqual(try declaration(object).network.imageReferer?.covers, false)
    }

    func testAllExportsRunAtDeclaredMinimumHostAPI17() async throws {
        var object = try XCTUnwrap(sourceJSON)
        object["hostAPI"] = ["minimum": "1.7", "maximumExclusive": "1.8"]
        let minimum = try makeSource(object)
        XCTAssertEqual(minimum.declaration.selectedHostAPIVersion, HostAPIVersion(major: 1, minor: 7))
        do {
            let search = try await minimum.search(title: "one piece", limit: 2, offset: 0)
            let popular = try await minimum.popular(limit: 2, offset: 0)
            let new = try await minimum.newTitles(limit: 2, offset: 0)
            let detail = try await minimum.mangaDetail(id: MangaGokuFixture.listing)
            let chapters = try await minimum.chapters(mangaId: MangaGokuFixture.listing)
            let pages = try await minimum.pageURLs(chapterId: MangaGokuFixture.chapter, preferDataSaver: false)
            let url = try await minimum.webURL(forManga: MangaGokuFixture.listing)
            XCTAssertEqual(search.count, 2)
            XCTAssertEqual(popular.count, 2)
            XCTAssertEqual(new.count, 2)
            XCTAssertFalse(detail.description.isEmpty)
            XCTAssertEqual(chapters.count, 1388)
            XCTAssertEqual(pages.count, 17)
            XCTAssertEqual(url?.absoluteString, MangaGokuFixture.base + "/manga/" + MangaGokuFixture.listing)
        } catch { XCTFail("Declared Host API 1.7 exports failed: \(error)") }
    }
}
