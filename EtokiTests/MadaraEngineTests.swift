import CryptoKit
import XCTest
@testable import Etoki

private enum MadaraFixture {
    static let root = FixtureSite.root.appendingPathComponent("madara")

    static let script: String = {
        let url = root.appendingPathComponent("engine.js")
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else {
            preconditionFailure("missing Madara engine fixture")
        }
        return text
    }()

    static let index: Data = {
        let url = root.appendingPathComponent("index.json")
        guard let data = try? Data(contentsOf: url) else { preconditionFailure("missing Madara index") }
        return data
    }()

    static func text(_ name: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(name), encoding: .utf8)
    }
}

private actor MadaraTransport: HostHTTPTransport {
    struct Call {
        let method: String
        let url: String
        let referer: String?
    }

    private(set) var calls: [Call] = []
    private var statusOverrides: [String: (Int, [String: String])] = [:]

    func send(_ request: URLRequest) async throws -> HostHTTPTransportResponse {
        let url = try XCTUnwrap(request.url)
        let method = request.httpMethod ?? "GET"
        calls.append(Call(method: method, url: url.absoluteString,
                          referer: request.value(forHTTPHeaderField: "Referer")))
        if let override = statusOverrides[url.path] {
            return HostHTTPTransportResponse(statusCode: override.0, url: url, headers: override.1,
                                             body: Data(), connectedPeerAddress: "93.184.216.34")
        }
        let html: String
        if url.host == "synthetic.test" {
            let path = url.path.hasSuffix("/") ? url.path : url.path + "/"
            guard let fixture = syntheticFixture(path: path) else {
                return missingResponse(for: url)
            }
            html = fixture
        } else {
            let path = url.path.hasSuffix("/") ? url.path : url.path + "/"
            guard let file = lilyFixture(path: path, url: url, method: method) else {
                return missingResponse(for: url)
            }
            html = try MadaraFixture.text(file)
        }
        return HostHTTPTransportResponse(statusCode: 200, url: url, headers: ["Content-Type": "text/html"],
                                         body: Data(html.utf8), connectedPeerAddress: "93.184.216.34")
    }

    private func syntheticFixture(path: String) -> String? {
        switch path {
        case "/read/series/", "/":
            return #"""
                <div class="page-item-detail">
                  <a href="https://synthetic.test/read/series/sample/"><img data-src="/cover-lazy.jpg"
                    data-lazy-src="/cover-fallback.jpg" src="data:image/gif;base64,placeholder"></a>
                  <h3><a href="https://synthetic.test/read/series/sample/">Synthetic Sample &#039;One&#039;</a></h3>
                </div>
                <div class="page-item-detail">
                  <a href="https://synthetic.test/read/series/sample-two/"><img data-lazy-src="/cover-fallback.jpg" src="data:image/gif;base64,placeholder"></a>
                  <h3><a href="https://synthetic.test/read/series/sample-two/">Synthetic Sample Two &amp;lt;b&amp;gt;</a></h3>
                </div>
                <div class="page-item-detail">
                  <a href="https://synthetic.test/wrong/read/series/bad/"><img src="/ignored.jpg"></a>
                  <h3><a href="https://synthetic.test/wrong/read/series/bad/">Outside Directory</a></h3>
                </div>
                """#
        case "/read/series/sample/ajax/chapters/":
            return #"<li class="wp-manga-chapter"><a href="https://synthetic.test/read/series/sample/chapter-08/">Chapter 08</a></li>"#
        case "/read/series/sample/chapter-08/":
            return #"<img class="wp-manga-chapter-img" data-src="/scan/one.jpg" src="data:image/gif;base64,placeholder">"#
        default:
            return nil
        }
    }

    private func lilyFixture(path: String, url: URL, method: String) -> String? {
        if path == "/" || path == "/page/2/" { return "search.html" }
        if path == "/comic/" && url.absoluteString.contains("m_orderby=views") { return "popular.html" }
        if path == "/comic/" && url.absoluteString.contains("m_orderby=latest") { return "latest.html" }
        if path == "/comic/page/2/" && url.absoluteString.contains("m_orderby=views") {
            return "popular-page-2.html"
        }
        if path == "/comic/housewife-x-jk/" && method == "GET" { return "detail.html" }
        if path == "/comic/housewife-x-jk/ajax/chapters/" && method == "POST" { return "chapters.html" }
        if path == "/comic/housewife-x-jk/chapter-40-1/" { return "chapter.html" }
        return nil
    }

    private func missingResponse(for url: URL) -> HostHTTPTransportResponse {
        HostHTTPTransportResponse(statusCode: 599, url: url, headers: [:], body: Data(),
                                  connectedPeerAddress: "93.184.216.34")
    }

    func recorded() -> [Call] { calls }

    func overrideStatus(_ status: Int, headers: [String: String] = [:], forPath path: String) {
        statusOverrides[path] = (status, headers)
    }
}

private struct MadaraResolver: HostNameResolving {
    func addresses(for host: String) async throws -> [String] { ["93.184.216.34"] }
}

private final class MadaraHost: ExtensionSourceHosting {
    let transport = MadaraTransport()

    func capabilities(for declaration: SourceDeclaration,
                      operation: SourceOperation,
                      invocationID: UUID) -> [ExtensionHostCapability] {
        let client = HostHTTPClient(sourceID: declaration.qualifiedId,
                                    allowedOrigins: declaration.network.httpOrigins,
                                    transport: transport, resolver: MadaraResolver())
        return [HostHTTPJSCapability(client: client)]
    }
}

@MainActor
final class MadaraEngineTests: XCTestCase {
    private let qualifiedID = "77777777-7777-4777-8777-777777777777:lilymanga"
    private var host: MadaraHost!
    private var source: ExtensionSource!
    private var declarationJSON: [String: Any]!

    override func setUpWithError() throws {
        try super.setUpWithError()
        host = MadaraHost()
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: MadaraFixture.index) as? [String: Any])
        let indexURL = try XCTUnwrap(URL(string: "https://example.test/index.json"))
        let result = RepositoryIndexValidator.validate(json: MadaraFixture.index, indexURL: indexURL)
        guard case .success = result else { XCTFail("index rejected: \(result)"); return }
        declarationJSON = try XCTUnwrap(((root["bundles"] as? [[String: Any]])?.first?["sources"] as? [[String: Any]])?.first)
        let declaration = try makeDeclaration(declarationJSON, id: qualifiedID)
        XCTAssertEqual(declaration.engine, "madaraTheme")
        XCTAssertEqual(declaration.adult, .none)
        XCTAssertEqual(declaration.network.httpOrigins, ["https://lilymanga.net"])
        let lifecycle = SourceLifecycleRegistry()
        try lifecycle.register(declaration)
        source = ExtensionSource(declaration: declaration, script: MadaraFixture.script, isNSFW: false,
                                 lifecycle: lifecycle, host: host, showAdultContent: { true })
    }

    private func makeDeclaration(_ object: [String: Any], id: String) throws -> SourceDeclaration {
        let data = try JSONSerialization.data(withJSONObject: object)
        let json = try XCTUnwrap(String(data: data, encoding: .utf8))
        return try PortFixtures.declaration(json, qualifiedId: id)
    }

    func testIndexPinsFixtureEngineAndDeclaresExpectedSourcePolicy() throws {
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: MadaraFixture.index) as? [String: Any])
        let bundle = try XCTUnwrap((root["bundles"] as? [[String: Any]])?.first)
        let expected = SHA256.hash(data: Data(MadaraFixture.script.utf8)).map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(bundle["scriptSHA256"] as? String, expected)
        XCTAssertEqual((bundle["id"] as? String), "madara")
        XCTAssertEqual(source.declaration.languages.tags, ["en"])
        XCTAssertEqual(source.declaration.network.assetOrigins, ["https://lilymanga.net"])
    }

    func testSearchAndDetailParseLilyManga() async throws {
        let results = try await source.search(title: "housewife", limit: 10, offset: 0)
        XCTAssertEqual(results.first?.title, "Housewife X JK")
        let detail = try await source.mangaDetail(id: "housewife-x-jk")
        XCTAssertFalse(detail.description.isEmpty)
        XCTAssertTrue(detail.tags.contains { $0.name == "Yuri" })
        XCTAssertEqual(detail.readingMode, .vertical)   // bundle v2, Host API 1.5
        XCTAssertEqual(detail.status, "ongoing")
    }

    /// The site matches an apostrophe exactly and stores a straight one, while an iPhone types ’.
    func testSearchSendsAStraightApostropheOnEveryPage() async throws {
        _ = try await source.search(title: "Enemy’s Cold", limit: 2, offset: 0)
        _ = try await source.search(title: "Enemy’s Cold", limit: 2, offset: 4)
        let queries = await host.transport.recorded().compactMap {
            URLComponents(string: $0.url)?.queryItems?.first { $0.name == "s" }?.value
        }
        XCTAssertGreaterThan(queries.count, 1)
        XCTAssertEqual(Set(queries), ["Enemy's Cold"])
    }

    func testSearchRequestsPageTwoAndReturnsItsRows() async throws {
        let pageOne = try await source.search(title: "housewife", limit: 2, offset: 0)
        let pageTwo = try await source.search(title: "housewife", limit: 2, offset: 4)
        XCTAssertEqual(pageOne.count, 2)
        XCTAssertEqual(pageTwo.count, 2)
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.contains { $0.url.contains("/page/2/?s=housewife") })
    }

    func testPopularAndLatestUseDistinctFeedOrders() async throws {
        let popular = try await source.popular(limit: 10, offset: 0)
        let updates = try await source.latestUpdates(limitTitles: 10, offset: 0)
        XCTAssertFalse(popular.isEmpty)
        XCTAssertFalse(updates.isEmpty)
        XCTAssertNotEqual(popular.map(\.id), updates.map { $0.manga.id })
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.contains { $0.url.hasSuffix("/comic/?m_orderby=views") })
        XCTAssertTrue(calls.contains { $0.url.hasSuffix("/comic/?m_orderby=latest") })
        let housewifeUpdate = try XCTUnwrap(updates.first { $0.manga.id == "housewife-x-jk" })
        XCTAssertEqual(housewifeUpdate.chapterId, "housewife-x-jk/chapter-40-1")
        let chapters = try await source.chapters(mangaId: housewifeUpdate.manga.id)
        XCTAssertTrue(chapters.contains { $0.id == housewifeUpdate.chapterId })
    }

    func testFixedSitePageCursorDoesNotAssumeRequestedLimit() async throws {
        let first = try await source.popular(limit: 20, offset: 0)
        XCTAssertEqual(first.count, 12)
        let next = try await source.popular(limit: 20, offset: 20)
        XCTAssertFalse(next.isEmpty)
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.contains { $0.url.hasSuffix("/comic/page/2/?m_orderby=views") })
    }

    func testPopularRowsAcrossSmallLimitsHaveNoGaps() async throws {
        let first = try await source.popular(limit: 10, offset: 0)
        let second = try await source.popular(limit: 10, offset: 10)
        let third = try await source.popular(limit: 10, offset: 20)
        XCTAssertEqual(first.count, 10)
        XCTAssertEqual(second.count, 2)
        XCTAssertFalse(third.isEmpty)
        XCTAssertTrue(Set(first.map(\.id)).isDisjoint(with: Set(second.map(\.id))))
        XCTAssertTrue(Set(first.map(\.id)).isDisjoint(with: Set(third.map(\.id))))
    }

    func testPopularAndSearchTreatLaterPage404AsExhausted() async throws {
        let firstPopular = try await source.popular(limit: 20, offset: 0)
        XCTAssertEqual(firstPopular.count, 12)
        await host.transport.overrideStatus(404, forPath: "/comic/page/2")
        let nextPopular = try await source.popular(limit: 20, offset: 20)
        XCTAssertTrue(nextPopular.isEmpty)

        await host.transport.overrideStatus(404, forPath: "/page/2")
        let firstSearch = try await source.search(title: "housewife", limit: 2, offset: 0)
        XCTAssertEqual(firstSearch.count, 2)
        let nextSearch = try await source.search(title: "housewife", limit: 2, offset: 4)
        XCTAssertTrue(nextSearch.isEmpty)
    }

    func testPageOne404AndLaterPage500RemainHTTPFailures() async throws {
        await host.transport.overrideStatus(404, forPath: "/")
        do {
            _ = try await source.search(title: "absent", limit: 10, offset: 0)
            XCTFail("Page-one 404 was accepted")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .http(status: 404))
        }

        await host.transport.overrideStatus(200, forPath: "/")
        _ = try await source.popular(limit: 20, offset: 0)
        await host.transport.overrideStatus(500, forPath: "/comic/page/2")
        do {
            _ = try await source.popular(limit: 20, offset: 20)
            XCTFail("Page-two 500 was accepted")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .http(status: 500))
        }
    }

    func test429MapsToRateLimitedAndCarriesRetryDelay() async throws {
        await host.transport.overrideStatus(429, headers: ["Retry-After": "17"], forPath: "/comic")
        do {
            _ = try await source.popular(limit: 10, offset: 0)
            XCTFail("429 was accepted")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .rateLimited(retryAfterSeconds: 17))
        }
    }

    func testAjaxChaptersIsSinglePostAndPreservesChapterOrder() async throws {
        let chapters = try await source.chapters(mangaId: "housewife-x-jk")
        XCTAssertEqual(chapters.count, 43)
        XCTAssertEqual(chapters.first?.number, "40.1")
        XCTAssertEqual(chapters.last?.number, "00")
        let calls = await host.transport.recorded()
        XCTAssertEqual(calls.count, 1)
        let post = try XCTUnwrap(calls.first)
        XCTAssertEqual(post.method, "POST")
        XCTAssertTrue(post.url.hasSuffix("/comic/housewife-x-jk/ajax/chapters/"))
        XCTAssertEqual(post.referer, "https://lilymanga.net/comic/housewife-x-jk/")
    }

    func testPagesTrimImageURLsAndResolvePagingCursor() async throws {
        let pages = try await source.pageURLs(chapterId: "housewife-x-jk/chapter-40-1", preferDataSaver: false)
        XCTAssertTrue(pages.first?.absoluteString.hasPrefix("https://lilymanga.net/wp-content/uploads/WP-manga/data/") == true)
        XCTAssertFalse(pages.first?.absoluteString.hasPrefix(" ") == true)
    }

    private func makeSyntheticSource() throws -> ExtensionSource {
        var synthetic = try XCTUnwrap(declarationJSON)
        synthetic["localId"] = "synthetic"
        synthetic["name"] = "Synthetic Madara"
        synthetic["network"] = ["httpOrigins": ["https://synthetic.test"],
                                "browserOrigins": [], "assetOrigins": ["https://synthetic.test"]]
        synthetic["configuration"] = ["baseURL": "https://synthetic.test", "directory": "read/series"]
        let declaration = try makeDeclaration(synthetic, id: "77777777-7777-4777-8777-777777777777:synthetic")
        let lifecycle = SourceLifecycleRegistry()
        try lifecycle.register(declaration)
        return ExtensionSource(declaration: declaration, script: MadaraFixture.script,
                               isNSFW: false, lifecycle: lifecycle, host: host,
                               showAdultContent: { true })
    }

    func testSearchPreservesDoubleEscapedMarkupAsText() async throws {
        let syntheticSource = try makeSyntheticSource()
        let matches = try await syntheticSource.search(title: "sample", limit: 10, offset: 0)
        XCTAssertEqual(matches.first { $0.id == "sample-two" }?.title, "Synthetic Sample Two &lt;b&gt;")
    }

    func testSameEngineSupportsSyntheticBaseAndTwoSegmentDirectory() async throws {
        let secondSource = try makeSyntheticSource()
        let matches = try await secondSource.search(title: "sample", limit: 10, offset: 0)
        XCTAssertEqual(matches.count, 2)
        XCTAssertEqual(matches.first?.id, "sample")
        XCTAssertEqual(matches.first?.title, "Synthetic Sample 'One'")
        XCTAssertEqual(matches.map { $0.coverURL?.absoluteString },
                       ["https://synthetic.test/cover-lazy.jpg", "https://synthetic.test/cover-fallback.jpg"])
        let chapters = try await secondSource.chapters(mangaId: "sample")
        XCTAssertEqual(chapters.map(\.id), ["sample/chapter-08"])
        XCTAssertEqual(chapters.first?.number, "08")
        let pages = try await secondSource.pageURLs(chapterId: "sample/chapter-08", preferDataSaver: false)
        XCTAssertEqual(pages.map(\.absoluteString), ["https://synthetic.test/scan/one.jpg"])
    }

    func testForgedCursorIsRejected() async throws {
        let capabilities = host.capabilities(for: source.declaration, operation: .popular, invocationID: UUID())
        let runtime = ExtensionRuntime(bundleScript: MadaraFixture.script, declaration: source.declaration,
                                       capabilities: capabilities)
        do {
            _ = try await runtime.invoke(.popular,
                                         request: ["page": ["cursor": "madara-v1|popular||1|0|deadbeef",
                                                            "limit": 10]])
            XCTFail("Forged cursor was accepted")
        } catch let error as ExtensionInvocationError {
            XCTAssertEqual(error.code, .invalidRequest)
        }
    }

    func testMissingDirectoryReturnsInvalidRequest() async throws {
        var invalid = try XCTUnwrap(declarationJSON)
        invalid["localId"] = "missing-directory"
        invalid["configuration"] = ["baseURL": "https://synthetic.test"]
        invalid["network"] = ["httpOrigins": ["https://synthetic.test"],
                               "browserOrigins": [], "assetOrigins": ["https://synthetic.test"]]
        let declaration = try makeDeclaration(invalid, id: "77777777-7777-4777-8777-777777777777:missing-directory")
        let lifecycle = SourceLifecycleRegistry()
        try lifecycle.register(declaration)
        let invalidSource = ExtensionSource(declaration: declaration, script: MadaraFixture.script,
                                            isNSFW: false, lifecycle: lifecycle, host: host,
                                            showAdultContent: { true })
        do {
            _ = try await invalidSource.search(title: "test", limit: 10, offset: 0)
            XCTFail("Missing directory was accepted")
        } catch {
            let calls = await host.transport.recorded()
            XCTAssertTrue(calls.isEmpty)
        }
    }

}
