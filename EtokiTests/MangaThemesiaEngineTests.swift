import CryptoKit
import XCTest
@testable import Etoki

private enum MangaThemesiaFixture {
    static let root = FixtureSite.root.appendingPathComponent("mangathemesia")
    static let script: String = {
        guard let data = try? Data(contentsOf: root.appendingPathComponent("engine.js")),
              let value = String(data: data, encoding: .utf8) else { preconditionFailure("missing MangaThemesia engine") }
        return value
    }()
    static let index: Data = {
        guard let data = try? Data(contentsOf: root.appendingPathComponent("index.json")) else {
            preconditionFailure("missing MangaThemesia index")
        }
        return data
    }()
    static func text(_ name: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(name), encoding: .utf8)
    }
}

private actor MangaThemesiaTransport: HostHTTPTransport {
    struct Call { let method: String; let url: String }
    private(set) var calls: [Call] = []
    private var overrides: [String: Int] = [:]
    private var forced: [String: String] = [:]
    private var searches: [String: String] = [:]

    func send(_ request: URLRequest) async throws -> HostHTTPTransportResponse {
        let url = try XCTUnwrap(request.url)
        calls.append(Call(method: request.httpMethod ?? "GET", url: url.absoluteString))
        let path = normalizedPath(url.path)
        if let status = overrides[path], status != 200 {
            return response(url: url, status: status, body: "")
        }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "s" }?.value
        if let query, let body = searches[path + query] { return response(url: url, status: 200, body: body) }
        if let body = forced[path] { return response(url: url, status: 200, body: body) }
        let body = url.host == "synthetic.test" ? syntheticBody(path: path) : capturedBody(for: url, path: path)
        guard let body else { return response(url: url, status: 599, body: "") }
        return response(url: url, status: overrides[path] ?? 200, body: body)
    }

    private func syntheticBody(path: String) -> String? {
        switch path {
        case "/", "/read/series/":
            return #"<div class="bsx"><a href="https://synthetic.test/read/series/foo/" title="Synthetic &#8217;Foo"><img src="https://synthetic.test/cover.jpg"></a><div class="tt">Synthetic Foo</div></div>"#
        case "/read/series/foo/":
            return #"""
                <ul id="chapterlist"><li data-num="9">
                  <a href="https://synthetic.test/foo-chapter-9/">
                    <span class="chapternum">Chapter 9</span>
                    <span class="chapterdate">January 1, 2026</span>
                  </a>
                </li></ul>
                """#
        case "/foo-chapter-9/":
            return #"<script>ts_reader.run({"sources":[{"images":["https:\/\/synthetic.test\/one.webp"]}]});</script>"#
        default:
            return nil
        }
    }

    private func capturedBody(for url: URL, path: String) -> String? {
        if let file = searchFixture(for: url) { return try? MangaThemesiaFixture.text(file) }
        if let file = popularFixture(for: url) { return try? MangaThemesiaFixture.text(file) }
        switch path {
        case "/": return try? MangaThemesiaFixture.text("home.html")
        case "/comics/the-postman-walking-through-the-apocalypse/":
            return try? MangaThemesiaFixture.text("detail.html")
        case "/the-postman-walking-through-the-apocalypse-chapter-1/":
            return try? MangaThemesiaFixture.text("chapter.html")
        case "/the-postman-walking-through-the-apocalypse-chapter-48/":
            return try? MangaThemesiaFixture.text("chapter-locked.html")
        default: return nil
        }
    }

    private func searchFixture(for url: URL) -> String? {
        guard url.query?.contains("s=") == true else { return nil }
        let path = normalizedPath(url.path)
        if path == "/" { return "search.html" }
        if path == "/page/2/" { return "search-page-2.html" }
        if path.hasPrefix("/page/") { return nil }
        return nil
    }

    private func popularFixture(for url: URL) -> String? {
        guard normalizedPath(url.path) == "/comics/", url.query?.contains("order=popular") == true else { return nil }
        if url.query?.contains("page=2") == true { return "popular-page-2.html" }
        if url.query?.contains("page=999") == true { return "popular-empty.html" }
        return "popular.html"
    }

    private func normalizedPath(_ path: String) -> String {
        path == "/" || path.hasSuffix("/") ? path : path + "/"
    }

    private func response(url: URL, status: Int, body: String) -> HostHTTPTransportResponse {
        HostHTTPTransportResponse(statusCode: status, url: url, headers: ["Content-Type": "text/html"],
                                  body: Data(body.utf8), connectedPeerAddress: "93.184.216.34")
    }
    func recorded() -> [Call] { calls }
    func overrideStatus(_ status: Int, forPath path: String) { overrides[path] = status }
    func setBody(_ body: String, forPath path: String) { forced[path] = body }
    func setSearch(_ query: String, path: String = "/", ids: [String]) {
        searches[path + query] = "<html>" + ids.map {
            "<div class=\"bsx\"><a href=\"https://en-thunderscans.com/comics/\($0)/\" title=\"\($0)\"></a></div>"
        }.joined() + "</html>"
    }
}

private struct MangaThemesiaResolver: HostNameResolving {
    func addresses(for host: String) async throws -> [String] { ["93.184.216.34"] }
}
private final class MangaThemesiaHost: ExtensionSourceHosting {
    let transport = MangaThemesiaTransport()
    func capabilities(for declaration: SourceDeclaration, operation: SourceOperation,
                      invocationID: UUID) -> [ExtensionHostCapability] {
        let client = HostHTTPClient(sourceID: declaration.qualifiedId, allowedOrigins: declaration.network.httpOrigins,
                                    transport: transport, resolver: MangaThemesiaResolver())
        return [HostHTTPJSCapability(client: client)]
    }
}

@MainActor
final class MangaThemesiaEngineTests: XCTestCase {
    private let sourceID = "77777777-7777-4777-8777-777777777777:thunderscans"
    private var host: MangaThemesiaHost!
    private var source: ExtensionSource!
    private var declarationJSON: [String: Any]!

    override func setUpWithError() throws {
        try super.setUpWithError()
        host = MangaThemesiaHost()
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: MangaThemesiaFixture.index) as? [String: Any])
        let result = RepositoryIndexValidator.validate(json: MangaThemesiaFixture.index,
                                                       indexURL: try XCTUnwrap(URL(string: "https://example.test/index.json")))
        guard case .success = result else { XCTFail("index rejected: \(result)"); return }
        declarationJSON = try XCTUnwrap(((root["bundles"] as? [[String: Any]])?.first?["sources"] as? [[String: Any]])?.first)
        let declaration = try makeDeclaration(declarationJSON, id: sourceID)
        let lifecycle = SourceLifecycleRegistry()
        try lifecycle.register(declaration)
        source = ExtensionSource(declaration: declaration, script: MangaThemesiaFixture.script, isNSFW: false,
                                 lifecycle: lifecycle, host: host, declaresAdultTitles: true, showAdultContent: { true })
    }

    private func makeDeclaration(_ object: [String: Any], id: String) throws -> SourceDeclaration {
        let data = try JSONSerialization.data(withJSONObject: object)
        return try PortFixtures.declaration(XCTUnwrap(String(data: data, encoding: .utf8)), qualifiedId: id)
    }

    func testIndexPinsFixtureEngineAndDeclaresExpectedSourcePolicy() throws {
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: MangaThemesiaFixture.index) as? [String: Any])
        let bundle = try XCTUnwrap((root["bundles"] as? [[String: Any]])?.first)
        let sourceObject = try XCTUnwrap((bundle["sources"] as? [[String: Any]])?.first)
        let expected = SHA256.hash(data: Data(MangaThemesiaFixture.script.utf8)).map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(bundle["id"] as? String, "mangathemesia")
        XCTAssertEqual(bundle["scriptSHA256"] as? String, expected)
        XCTAssertEqual(source.declaration.engine, "mangaThemesiaTheme")
        XCTAssertEqual(source.declaration.adult, .mixed)
        XCTAssertEqual(source.declaration.network.httpOrigins, ["https://en-thunderscans.com"])
        XCTAssertEqual(source.declaration.network.assetOrigins, ["https://en-thunderscans.com"])
        XCTAssertEqual(source.declaration.network.browserOrigins, [])
        XCTAssertEqual(sourceObject["localId"] as? String, "thunderscans")
    }

    func testSearchAndDetailParseThunderscans() async throws {
        let search = try await source.search(title: "postman", limit: 10, offset: 0)
        XCTAssertEqual(search.first?.title, "The Postman Walking Through the Apocalypse")
        XCTAssertEqual(search.first?.status, "ongoing")
        XCTAssertTrue(search.first?.coverURL?.absoluteString.contains("en-thunderscans.com") == true)
        let detail = try await source.mangaDetail(id: "the-postman-walking-through-the-apocalypse")
        XCTAssertTrue(detail.description.contains("doesn’t mean"))
        XCTAssertTrue(detail.tags.contains { $0.name == "Action" })
        XCTAssertEqual(detail.status, "ongoing")
        XCTAssertEqual(detail.year, 2026)
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.contains { $0.url.contains("/?s=postman") })
    }

    func testDetailContentRatingFollowsGenres() async throws {
        await host.transport.setBody(#"<h1 class="entry-title">Safe</h1><span class="mgen"><a>Action</a></span>"#,
                                     forPath: "/comics/safe/")
        await host.transport.setBody(#"<h1 class="entry-title">Mature</h1><span class="mgen"><a>Mature</a></span>"#,
                                     forPath: "/comics/mature/")
        await host.transport.setBody(#"<h1 class="entry-title">Adult</h1><span class="mgen"><a>Adult</a></span>"#,
                                     forPath: "/comics/adult/")
        for (id, rating) in [("safe", "safe"), ("mature", "suggestive"), ("adult", "erotica")] {
            let value = try await source.mangaDetail(id: id)
            XCTAssertEqual(value.contentRating, rating)
        }
    }

    func testEveryAdultTagIsRatedAndNoTagsMeansUnrated() async throws {
        let cases: [(id: String, tags: String, rating: String?)] = [
            ("smut", "<a>Action</a><a>SMUT</a>", "erotica"),
            ("manhwa-hot", "<a>Manhwa Hot</a>", "erotica"),
            ("hentai", "<a>Adult</a><a>Hentai</a>", "pornographic"),
            ("ecchi", "<a>Ecchi</a>", "suggestive"),
            ("young-adult", "<a>Young Adult</a>", "safe"),
            ("untagged", "", nil)
        ]
        for item in cases {
            await host.transport.setBody(
                "<h1 class=\"entry-title\">T</h1><span class=\"mgen\">\(item.tags)</span>",
                forPath: "/comics/\(item.id)/")
            let value = try await source.mangaDetail(id: item.id)
            XCTAssertEqual(value.contentRating, item.rating, item.id)
        }
    }

    func testExcludedTagsAreRefusedForDetailAndChapters() async throws {
        for tag in ["Lolicon", "Shotacon"] {
            let id = tag.lowercased()
            await host.transport.setBody(
                "<h1 class=\"entry-title\">T</h1><span class=\"mgen\"><a>Adult</a><a>\(tag)</a></span>"
                    + "<div id=\"chapterlist\"><li data-num=\"1\"><a href=\"https://en-thunderscans.com/t-chapter-1/\">1</a></li></div>",
                forPath: "/comics/\(id)/")
            do { _ = try await source.mangaDetail(id: id); XCTFail("\(tag) detail was served") } catch {}
            do { _ = try await source.chapters(mangaId: id); XCTFail("\(tag) chapters were served") } catch {}
        }
    }

    func testPopularAndLatestUseDistinctFeeds() async throws {
        let popular = try await source.popular(limit: 10, offset: 0)
        let latest = try await source.latestUpdates(limitTitles: 10, offset: 0)
        XCTAssertFalse(popular.isEmpty)
        XCTAssertFalse(latest.isEmpty)
        XCTAssertNotEqual(popular.first?.id, latest.first?.manga.id)
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.contains { $0.url.contains("/comics/?page=1&order=popular") })
        XCTAssertTrue(calls.contains { $0.url == "https://en-thunderscans.com/" })
    }

    func testLatestChapterIdsAreNewestUnlockedChapters() async throws {
        let updates = try await source.latestUpdates(limitTitles: 20, offset: 0)
        XCTAssertTrue(updates.allSatisfy { !$0.chapterId.isEmpty && !$0.chapterId.hasPrefix("comics/") })
        XCTAssertFalse(updates.contains { $0.chapterId == "the-postman-walking-through-the-apocalypse" })
        let html = #"""
            <div id="manga-posts">
            <div class="bs styletere">
              <a href="https://en-thunderscans.com/comics/only-locked/" title="Only Locked"></a>
              <div class="chapter-list"><a href="https://en-thunderscans.com/paid-2/"><i class="fa-coins"></i>Chapter 2</a>
                <a href="https://en-thunderscans.com/all-chapters/">All Chapters</a></div>
            </div>
            <div class="bs styletere">
              <a href="https://en-thunderscans.com/comics/mixed/" title="Mixed"><img src="/latest-cover.jpg"></a>
              <div class="chapter-list"><a href="https://en-thunderscans.com/paid-3/"><i class="fa-coins"></i>Chapter 3</a>
                <a href="https://en-thunderscans.com/free-2/">Chapter 2</a>
                <a href="https://en-thunderscans.com/comics/mixed/">All Chapters</a></div>
            </div>
            </div>
            """#
        await host.transport.setBody(html, forPath: "/")
        let lifecycle = SourceLifecycleRegistry()
        try lifecycle.register(source.declaration)
        let freshSource = ExtensionSource(declaration: source.declaration, script: MangaThemesiaFixture.script,
                                          isNSFW: false, lifecycle: lifecycle, host: host,
                                          showAdultContent: { true })
        let synthetic = try await freshSource.latestUpdates(limitTitles: 10, offset: 0)
        XCTAssertEqual(synthetic.map(\.chapterId), ["free-2"])
        XCTAssertEqual(synthetic.first?.manga.id, "mixed")
        XCTAssertEqual(synthetic.first?.manga.coverURL?.absoluteString, "https://en-thunderscans.com/latest-cover.jpg")
    }

    func testLatestUpdatesPagesWithinHomeAndThenEnds() async throws {
        let first = try await source.latestUpdates(limitTitles: 2, offset: 0)
        XCTAssertEqual(first.count, 2)
        _ = try await source.latestUpdates(limitTitles: 2, offset: 2)
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.allSatisfy { !$0.url.contains("/page/") })
        XCTAssertTrue(calls.allSatisfy { $0.url == "https://en-thunderscans.com/" })
    }

    func testPopularRowsAcrossSmallLimitsHaveNoGaps() async throws {
        let first = try await source.popular(limit: 2, offset: 0)
        let second = try await source.popular(limit: 2, offset: 2)
        let third = try await source.popular(limit: 2, offset: 4)
        XCTAssertEqual(first.count, 2)
        XCTAssertEqual(second.count, 2)
        XCTAssertEqual(third.count, 1)
        XCTAssertEqual(Set(first.map(\.id)).count, 2)
        XCTAssertTrue(Set(first.map(\.id)).isDisjoint(with: Set(second.map(\.id))))
        let next = try await source.popular(limit: 2, offset: 6)
        XCTAssertFalse(next.isEmpty)
        XCTAssertTrue(Set((first + second + third).map(\.id)).isDisjoint(with: Set(next.map(\.id))))
    }

    func testPopularEmptyLaterPageEndsFeed() async throws {
        let first = try await source.popular(limit: 5, offset: 0)
        XCTAssertEqual(first.count, 5)
        let second = try await source.popular(limit: 5, offset: 5)
        XCTAssertEqual(second.count, 5)
        await host.transport.setBody(try MangaThemesiaFixture.text("popular-empty.html"), forPath: "/comics/")
        let last = try await source.popular(limit: 5, offset: 10)
        XCTAssertTrue(last.isEmpty)
        let callsBeforeExhaustedRequest = await host.transport.recorded().count
        _ = try await source.popular(limit: 5, offset: 15)
        let callsAfterExhaustedRequest = await host.transport.recorded().count
        XCTAssertEqual(callsAfterExhaustedRequest, callsBeforeExhaustedRequest)
    }

    /// The site matches an apostrophe exactly, stores most titles with a straight one, and an iPhone types ’.
    func testSearchSendsAStraightApostrophe() async throws {
        await host.transport.setSearch("Don't Want", ids: ["forbidden-spells"])
        let results = try await source.search(title: "Don’t Want", limit: 10, offset: 0)
        XCTAssertEqual(results.map(\.id), ["forbidden-spells"])
        let calls = await host.transport.recorded()
        XCTAssertEqual(calls.count, 1)
    }

    func testSearchTriesACurlyApostropheWhenAStraightOneFindsNothing() async throws {
        await host.transport.setSearch("Barbarian's", ids: [])
        await host.transport.setSearch("Barbarian’s", ids: ["one", "two"])
        await host.transport.setSearch("Barbarian’s", path: "/page/2/", ids: ["three"])
        let first = try await source.search(title: "Barbarian's", limit: 2, offset: 0)
        XCTAssertEqual(first.map(\.id), ["one", "two"])
        // The next page must stay with the form that matched.
        let second = try await source.search(title: "Barbarian's", limit: 2, offset: 2)
        XCTAssertEqual(second.map(\.id), ["three"])
    }

    func testSearchWithoutAnApostropheAsksOnce() async throws {
        await host.transport.setSearch("nothing", ids: [])
        let results = try await source.search(title: "nothing", limit: 10, offset: 0)
        XCTAssertTrue(results.isEmpty)
        let calls = await host.transport.recorded()
        XCTAssertEqual(calls.count, 1)
    }

    func testSearchLaterPage404EndsFeed() async throws {
        _ = try await source.search(title: "postman", limit: 1, offset: 0)
        await host.transport.overrideStatus(404, forPath: "/page/2/")
        let end = try await source.search(title: "postman", limit: 1, offset: 1)
        XCTAssertTrue(end.isEmpty)
    }

    func testPageOne404RemainsHTTPFailure() async throws {
        await host.transport.overrideStatus(404, forPath: "/")
        do {
            _ = try await source.search(title: "not-found", limit: 10, offset: 0)
            XCTFail("page-one 404 accepted")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .http(status: 404))
        }
    }

    func testChaptersOmitLockedRowsAndKeepOrderAndNumbers() async throws {
        let chapters = try await source.chapters(mangaId: "the-postman-walking-through-the-apocalypse")
        XCTAssertEqual(chapters.count, 3)
        XCTAssertEqual(chapters.first?.id, "the-postman-walking-through-the-apocalypse-chapter-43")
        XCTAssertEqual(chapters.first?.number, "43")
        XCTAssertNotNil(chapters.first?.date)
        XCTAssertTrue(chapters.allSatisfy { !$0.id.contains("/comics/") })
        XCTAssertTrue(chapters.contains { $0.number == "41" })
    }

    func testPagesComeFromReaderScriptWithinAssetOrigin() async throws {
        let pages = try await source.pageURLs(chapterId: "the-postman-walking-through-the-apocalypse-chapter-1", preferDataSaver: false)
        XCTAssertEqual(pages.count, 17)
        XCTAssertTrue(pages.allSatisfy { $0.scheme == "https" && $0.host == "en-thunderscans.com" })
        XCTAssertTrue(pages.first?.absoluteString.contains("\\/") == false)
    }

    func testReaderScriptScannerHandlesParenthesesInStrings() async throws {
        var synthetic = try XCTUnwrap(declarationJSON)
        synthetic["localId"] = "synthetic"; synthetic["name"] = "Synthetic MangaThemesia"
        synthetic["network"] = ["httpOrigins": ["https://synthetic.test"], "browserOrigins": [], "assetOrigins": ["https://synthetic.test"]]
        synthetic["configuration"] = ["baseURL": "https://synthetic.test", "directory": "read/series"]
        let declaration = try makeDeclaration(synthetic, id: "77777777-7777-4777-8777-777777777777:synthetic")
        let lifecycle = SourceLifecycleRegistry(); try lifecycle.register(declaration)
        let second = ExtensionSource(declaration: declaration, script: MangaThemesiaFixture.script, isNSFW: false,
                                     lifecycle: lifecycle, host: host, showAdultContent: { true })
        let html = #"""
            <script>ts_reader.run({
              "noimagehtml":"missing ) placeholder",
              "sources":[{"images":[
                "https:\/\/synthetic.test\/scan\/(page).webp",
                "https:\/\/synthetic.test\/scan\/two.webp"
              ]}]
            });</script>
            """#
        await host.transport.setBody(html, forPath: "/foo-paren/")
        let pages = try await second.pageURLs(chapterId: "foo-paren", preferDataSaver: false)
        XCTAssertEqual(pages.map(\.absoluteString), [
            "https://synthetic.test/scan/(page).webp",
            "https://synthetic.test/scan/two.webp"
        ])
    }

    func testLockedChapterPagesFail() async throws {
        do {
            _ = try await source.pageURLs(chapterId: "the-postman-walking-through-the-apocalypse-chapter-48", preferDataSaver: false)
            XCTFail("locked chapter returned pages")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .invocation(.invalidResult))
        }
    }

    func testForgedCursorIsRejected() async throws {
        let capabilities = host.capabilities(for: source.declaration, operation: .popular, invocationID: UUID())
        let runtime = ExtensionRuntime(bundleScript: MangaThemesiaFixture.script, declaration: source.declaration,
                                       capabilities: capabilities)
        do {
            _ = try await runtime.invoke(.popular, request: ["page": ["cursor": "mangathemesia-v1|popular||1|0|deadbeef", "limit": 5]])
            XCTFail("forged cursor accepted")
        } catch let error as ExtensionInvocationError { XCTAssertEqual(error.code, .invalidRequest) }
    }

    func testMissingDirectoryReturnsInvalidRequest() async throws {
        var invalid = try XCTUnwrap(declarationJSON)
        invalid["localId"] = "missing-directory"
        invalid["configuration"] = ["baseURL": "https://synthetic.test"]
        invalid["network"] = ["httpOrigins": ["https://synthetic.test"], "browserOrigins": [], "assetOrigins": ["https://synthetic.test"]]
        let declaration = try makeDeclaration(invalid, id: "77777777-7777-4777-8777-777777777777:missing-directory")
        let lifecycle = SourceLifecycleRegistry(); try lifecycle.register(declaration)
        let invalidSource = ExtensionSource(declaration: declaration, script: MangaThemesiaFixture.script,
                                            isNSFW: false, lifecycle: lifecycle, host: host, showAdultContent: { true })
        do {
            _ = try await invalidSource.search(title: "sample", limit: 5, offset: 0)
            XCTFail("missing directory accepted")
        } catch {
            let calls = await host.transport.recorded()
            XCTAssertTrue(calls.isEmpty)
        }
    }

    func testSameEngineSupportsSyntheticSite() async throws {
        var synthetic = try XCTUnwrap(declarationJSON)
        synthetic["localId"] = "synthetic"; synthetic["name"] = "Synthetic MangaThemesia"
        synthetic["network"] = ["httpOrigins": ["https://synthetic.test"], "browserOrigins": [], "assetOrigins": ["https://synthetic.test"]]
        synthetic["configuration"] = ["baseURL": "https://synthetic.test", "directory": "read/series"]
        let declaration = try makeDeclaration(synthetic, id: "77777777-7777-4777-8777-777777777777:synthetic")
        let lifecycle = SourceLifecycleRegistry(); try lifecycle.register(declaration)
        let second = ExtensionSource(declaration: declaration, script: MangaThemesiaFixture.script, isNSFW: false,
                                     lifecycle: lifecycle, host: host, showAdultContent: { true })
        let results = try await second.search(title: "foo", limit: 10, offset: 0)
        XCTAssertEqual(results.first?.id, "foo")
        XCTAssertEqual(results.first?.title, "Synthetic ’Foo")
        let chapters = try await second.chapters(mangaId: "foo")
        XCTAssertEqual(chapters.map(\.id), ["foo-chapter-9"])
        let pages = try await second.pageURLs(chapterId: "foo-chapter-9", preferDataSaver: false)
        XCTAssertEqual(pages.map(\.absoluteString), ["https://synthetic.test/one.webp"])
    }

    func testChapterIDsMustBeSingleRootSegments() async throws {
        do {
            _ = try await source.pageURLs(chapterId: "comics/chapter-1", preferDataSaver: false)
            XCTFail("chapter id under directory accepted")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .invocation(.invalidRequest))
        }
    }

    func testPageRejectsOffOriginImages() async throws {
        await host.transport.setBody(
            #"<script>ts_reader.run({"sources":[{"images":["https://other.test/image.webp"]}]});</script>"#,
            forPath: "/the-postman-walking-through-the-apocalypse-chapter-1/")
        do {
            _ = try await source.pageURLs(chapterId: "the-postman-walking-through-the-apocalypse-chapter-1", preferDataSaver: false)
            XCTFail("off-origin image accepted")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .invocation(.invalidResult))
        }
    }
}
