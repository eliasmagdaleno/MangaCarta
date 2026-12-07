import CryptoKit
import XCTest
@testable import MangaCarta

private enum CubariFixture {
    static let root = FixtureSite.root.appendingPathComponent("cubari")
    static let rawPath = "raw/catgirl-v/cubari/d/catgirl-v/main/series/Masaoki%20Shindou/RuriDragon/cubari.json"
    static let gistSlug = base64(rawPath)
    static let gistID = "gist/" + gistSlug
    static let imgurID = "imgur/SYGeZwq+SYGeZwq"
    static let syntheticID = "gist/synthetic"
    static let syntheticPath = "/read/api/gist/series/synthetic/"
    static let script: String = {
        guard let value = try? text("engine.js") else { preconditionFailure("missing Cubari engine") }
        return value
    }()
    static let index: Data = {
        guard let value = try? Data(contentsOf: root.appendingPathComponent("index.json")) else {
            preconditionFailure("missing Cubari index")
        }
        return value
    }()

    static func text(_ name: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(name), encoding: .utf8)
    }

    static func base64(_ value: String) -> String {
        Data(value.utf8).base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    static func chapterID(kind: String = "gist", slug: String = "synthetic", chapter: String, group: String) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: [kind, slug, chapter, group], options: .withoutEscapingSlashes)
        return "c1:" + base64(try XCTUnwrap(String(data: data, encoding: .utf8)))
    }
}

private actor CubariTransport: HostHTTPTransport {
    struct Call { let method: String; let url: String }
    private var calls: [Call] = []
    private var bodies: [String: String] = [:]
    private var statuses: [String: Int] = [:]

    func send(_ request: URLRequest) async throws -> HostHTTPTransportResponse {
        let url = try XCTUnwrap(request.url)
        calls.append(Call(method: request.httpMethod ?? "GET", url: url.absoluteString))
        let path = url.path.hasSuffix("/") ? url.path : url.path + "/"
        let body: String
        if let override = bodies[path] {
            body = override
        } else if path == "/read/api/gist/series/\(CubariFixture.gistSlug)/" {
            body = try CubariFixture.text("gist-series.json")
        } else if path == "/read/api/imgur/series/SYGeZwq+SYGeZwq/" {
            body = try CubariFixture.text("imgur-series.json")
        } else if path == "/read/api/imgur/chapter/SYGeZwq/" || path == "/proxy/api/imgur/chapter/SYGeZwq/" {
            body = try CubariFixture.text("imgur-pages.json")
        } else if path.contains("/series/") {
            body = try CubariFixture.text("synthetic-series.json")
        } else {
            body = "{}"
        }
        return HostHTTPTransportResponse(statusCode: statuses[path] ?? 200, url: url,
                                         headers: ["Content-Type": "application/json", "Retry-After": "17"],
                                         body: Data(body.utf8), connectedPeerAddress: "93.184.216.34")
    }

    func recorded() -> [Call] { calls }
    func setBody(_ value: String, path: String = CubariFixture.syntheticPath) { bodies[path] = value }
    func setStatus(_ status: Int, path: String = CubariFixture.syntheticPath) { statuses[path] = status }
}

private struct CubariResolver: HostNameResolving {
    func addresses(for host: String) async throws -> [String] { ["93.184.216.34"] }
}

private final class CubariHost: ExtensionSourceHosting {
    let transport = CubariTransport()

    func capabilities(for declaration: SourceDeclaration, operation: SourceOperation,
                      invocationID: UUID) -> [ExtensionHostCapability] {
        let client = HostHTTPClient(sourceID: declaration.qualifiedId, allowedOrigins: declaration.network.httpOrigins,
                                    transport: transport, resolver: CubariResolver())
        return [HostHTTPJSCapability(client: client)]
    }
}

@MainActor
final class CubariEngineTests: XCTestCase {
    private let sourceID = "77777777-7777-4777-8777-777777777777:cubari"
    private var host: CubariHost!
    private var source: ExtensionSource!
    private var declarationJSON: [String: Any]!

    override func setUpWithError() throws {
        try super.setUpWithError()
        host = CubariHost()
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: CubariFixture.index) as? [String: Any])
        let result = RepositoryIndexValidator.validate(json: CubariFixture.index,
                                                       indexURL: try XCTUnwrap(URL(string: "https://example.test/index.json")))
        guard case .success = result else { XCTFail("index rejected: \(result)"); return }
        declarationJSON = try XCTUnwrap(((root["bundles"] as? [[String: Any]])?.first?["sources"] as? [[String: Any]])?.first)
        source = try makeSource()
    }

    private func makeSource(object: [String: Any]? = nil, showAdultContent: Bool = true) throws -> ExtensionSource {
        let data = try JSONSerialization.data(withJSONObject: object ?? declarationJSON!)
        let declaration = try PortFixtures.declaration(XCTUnwrap(String(data: data, encoding: .utf8)), qualifiedId: sourceID)
        let lifecycle = SourceLifecycleRegistry()
        try lifecycle.register(declaration)
        return ExtensionSource(declaration: declaration, script: CubariFixture.script, isNSFW: false,
                               lifecycle: lifecycle, host: host, declaresAdultTitles: true,
                               showAdultContent: { showAdultContent })
    }

    private func runtime(_ operation: SourceOperation, request: [String: Any],
                         using target: ExtensionSource? = nil) async throws -> Any {
        let declaration = (target ?? source!).declaration
        let capabilities = host.capabilities(for: declaration, operation: operation, invocationID: UUID())
        return try await ExtensionRuntime(bundleScript: CubariFixture.script, declaration: declaration,
                                          capabilities: capabilities).invoke(operation, request: request)
    }

    private func validator(_ target: ExtensionSource? = nil) -> ExtensionDomainValidator {
        let declaration = (target ?? source!).declaration
        return ExtensionDomainValidator(assetOrigins: declaration.network.assetOrigins,
                                         openAssetOrigins: declaration.network.openAssetOrigins,
                                         hostAPIVersion: declaration.selectedHostAPIVersion)
    }

    private func featuredSource(_ links: [String]) throws -> ExtensionSource {
        var object = try XCTUnwrap(declarationJSON)
        var configuration = try XCTUnwrap(object["configuration"] as? [String: Any])
        configuration["featuredSeries"] = links
        object["configuration"] = configuration
        return try makeSource(object: object)
    }

    private func setSyntheticPages(_ pages: Any, chapter: String = "2", group: String = "proxy") async throws {
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(CubariFixture.text("synthetic-series.json").utf8))
                                  as? [String: Any])
        var chapters = try XCTUnwrap(object["chapters"] as? [String: [String: Any]])
        var entry = try XCTUnwrap(chapters[chapter])
        entry["groups"] = [group: pages]
        chapters[chapter] = entry
        object["chapters"] = chapters
        let data = try JSONSerialization.data(withJSONObject: object)
        await host.transport.setBody(try XCTUnwrap(String(data: data, encoding: .utf8)))
    }

    private func assertSourceError(_ expected: ExtensionSourceError,
                                   operation: () async throws -> Void,
                                   file: StaticString = #filePath, line: UInt = #line) async {
        do {
            try await operation()
            XCTFail("Invalid response accepted", file: file, line: line)
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, expected, file: file, line: line)
        } catch {
            XCTFail("Unexpected error: \(error)", file: file, line: line)
        }
    }

    func testIndexPinsExactEngineAndDeclaresOnlyApprovedPolicy() throws {
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: CubariFixture.index) as? [String: Any])
        let bundle = try XCTUnwrap((root["bundles"] as? [[String: Any]])?.first)
        let digest = SHA256.hash(data: Data(CubariFixture.script.utf8)).map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(bundle["scriptSHA256"] as? String, digest)
        XCTAssertEqual(bundle["id"] as? String, "cubari")
        XCTAssertEqual(bundle["version"] as? Int, 1)
        XCTAssertEqual(source.declaration.engine, "cubari")
        XCTAssertEqual(source.declaration.adult, .mixed)
        XCTAssertEqual(source.declaration.languages.mode, .fixed)
        XCTAssertEqual(source.declaration.languages.tags, ["und"])
        XCTAssertTrue(source.declaration.network.openAssetOrigins)
        XCTAssertNil(source.declaration.network.imageLoadReports)
        XCTAssertEqual(source.declaration.network.httpOrigins, ["https://cubari.moe"])
        XCTAssertEqual(source.declaration.network.browserOrigins, ["https://cubari.moe"])
        XCTAssertEqual(source.declaration.network.assetOrigins, ["https://cubari.moe"])
        XCTAssertEqual((declarationJSON["hostAPI"] as? [String: String])?["minimum"], "1.4")
        XCTAssertEqual(source.homeFeedCapabilities, [.popular])
        XCTAssertEqual(source.homeRailTitles.first, "Featured")
        XCTAssertFalse(source.supportsTagBrowse)
        XCTAssertNil(source.imageLoadReportTarget)
    }

    func testCapturedGistSearchStampsIdentityAndAcceptsUndeclaredCover() async throws {
        let results = try await source.search(title: "https://cubari.moe/read/\(CubariFixture.gistID)/", limit: 10, offset: 0)
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.id, CubariFixture.gistID)
        XCTAssertEqual(results.first?.sourceId, sourceID)
        XCTAssertEqual(results.first?.title, "RuriDragon")
        XCTAssertEqual(results.first?.coverURL?.host, "ruridragon.com")
        XCTAssertNil(results.first?.contentRating)
        let calls = await host.transport.recorded()
        XCTAssertEqual(calls.map(\.url), ["https://cubari.moe/read/api/\(CubariFixture.gistID.replacingOccurrences(of: "/", with: "/series/"))/"])
        XCTAssertTrue(calls.allSatisfy { $0.method == "GET" })
    }

    func testRawAndGistLinksBecomeURLSafeBase64WithoutRequestingGitHub() async throws {
        let links = [
            ("https://raw.githubusercontent.com/owner/repo/main/file.json", "raw/owner/repo/main/file.json"),
            ("https://gist.githubusercontent.com/owner/abc/raw/rev/file.json", "gist/owner/abc/raw/rev/file.json"),
            ("https://raw.githubusercontent.com/owner/repo/main/%E6%BC%AB.json?ignored=yes", "raw/owner/repo/main/%E6%BC%AB.json")
        ]
        for (link, encoded) in links {
            let results = try await source.search(title: link, limit: 10, offset: 0)
            XCTAssertEqual(results.map(\.id), ["gist/" + CubariFixture.base64(encoded)])
        }
        let calls = await host.transport.recorded()
        XCTAssertEqual(calls.count, links.count)
        XCTAssertTrue(calls.allSatisfy { $0.url.hasPrefix("https://cubari.moe/read/api/gist/series/") })
        XCTAssertFalse(calls.contains { $0.url.contains("=") })
    }

    func testAlbumAndReaderLinksMapEveryAllowedKind() async throws {
        let links = [
            ("https://imgur.com/a/abc", "imgur/abc"), ("https://www.imgur.com/gallery/def", "imgur/def"),
            ("https://www.reddit.com/gallery/abc", "reddit/abc"), ("https://catbox.moe/c/abc", "catbox/abc"),
            ("https://imgchest.com/p/abc", "imgchest/abc"), ("https://cubari.moe/read/gist/abc/1/0/", "gist/abc"),
            ("https://cubari.moe/read/imgur/abc+def/", "imgur/abc+def")
        ]
        for (link, expected) in links {
            let results = try await source.search(title: link, limit: 10, offset: 0)
            XCTAssertEqual(results.map(\.id), [expected])
        }
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.allSatisfy { $0.url.hasPrefix("https://cubari.moe/read/api/") })
    }

    func testOrdinaryTextUnsupportedKindsAndLookalikeHostsAreEmptyExhaustedWithoutHTTP() async throws {
        let inputs = ["RuriDragon", "", "https://cubari.moe/read/nhentai/123/", "https://cubari.moe/read/mangadex/abc/",
                      "https://evil.imgur.com/a/abc", "https://imgur.com.evil.test/a/abc", "http://imgur.com/a/abc",
                      "https://user@cubari.moe/read/imgur/abc/", "https://cubari.moe:444/read/imgur/abc/",
                      "https://example.test/file.json", "https://imgur.com/a", "https://raw.githubusercontents.com/o/f",
                      "https://cubari.moe/read/imgur/../", "https://cubari.moe/read/imgur/%2f/", "https://cubari.moe/proxy/api/imgur/abc/"]
        for query in inputs {
            let value = try await runtime(.search, request: ["query": query, "page": ["cursor": NSNull(), "limit": 10]])
            let page = try validator().validateListingPage(value)
            XCTAssertTrue(page.items.isEmpty, query)
            XCTAssertTrue(page.exhausted, query)
            XCTAssertNil(page.nextCursor, query)
            XCTAssertTrue(page.warnings.isEmpty, query)
        }
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.isEmpty)
    }

    func testSearchLaterOffsetIsExhaustedWithoutRefetch() async throws {
        let query = "https://cubari.moe/read/gist/synthetic/"
        let first = try await source.search(title: query, limit: 1, offset: 0)
        let second = try await source.search(title: query, limit: 1, offset: 1)
        XCTAssertEqual(first.count, 1)
        XCTAssertTrue(second.isEmpty)
        let calls = await host.transport.recorded()
        XCTAssertEqual(calls.count, 1)
    }

    func testFeaturedUsesOnlyConfigurationAndPagesWithoutGapsOrDuplicates() async throws {
        let configured = try featuredSource(["https://cubari.moe/read/gist/synthetic/", "https://imgur.com/a/second",
                                              "https://cubari.moe/read/gist/synthetic/", "https://catbox.moe/c/third"])
        let first = try await configured.popular(limit: 2, offset: 0)
        let second = try await configured.popular(limit: 2, offset: 2)
        let third = try await configured.popular(limit: 2, offset: 4)
        XCTAssertEqual(first.map(\.id), ["gist/synthetic", "imgur/second"])
        XCTAssertEqual(second.map(\.id), ["catbox/third"])
        XCTAssertTrue(third.isEmpty)
        let calls = await host.transport.recorded()
        XCTAssertEqual(calls.count, 3)
        XCTAssertTrue(calls.allSatisfy { $0.url.contains("/read/api/") && $0.url.contains("/series/") })
    }

    func testUncuratedFeaturedIsEmptyAndExhaustedWithoutNetwork() async throws {
        let value = try await runtime(.popular, request: ["page": ["cursor": NSNull(), "limit": 10]])
        let page = try validator().validateListingPage(value)
        XCTAssertTrue(page.items.isEmpty)
        XCTAssertTrue(page.exhausted)
        XCTAssertNil(page.nextCursor)
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.isEmpty)
    }

    func testFeaturedCursorIsExplicitAndBoundToItsFeed() async throws {
        let configured = try featuredSource(["https://imgur.com/a/first", "https://imgchest.com/p/last"])
        let first = try validator(configured).validateListingPage(await runtime(.popular,
                    request: ["page": ["cursor": NSNull(), "limit": 1]], using: configured))
        XCTAssertFalse(first.exhausted)
        let cursor = try XCTUnwrap(first.nextCursor)
        let second = try validator(configured).validateListingPage(await runtime(.popular,
                     request: ["page": ["cursor": cursor, "limit": 1]], using: configured))
        XCTAssertEqual(second.items.map(\.id), ["imgchest/last"])
        XCTAssertTrue(second.exhausted)
        XCTAssertNil(second.nextCursor)
        for token in [cursor, "forged"] {
            do {
                _ = try await runtime(.search, request: ["query": "https://imgur.com/a/first",
                                                        "page": ["cursor": token, "limit": 1]], using: configured)
                XCTFail("Foreign cursor accepted")
            } catch let error as ExtensionInvocationError { XCTAssertEqual(error.code, .invalidRequest) }
        }
    }

    func testCapturedDetailAndChaptersEachUseOneSeriesRequest() async throws {
        let detail = try await source.mangaDetail(id: CubariFixture.gistID)
        XCTAssertFalse(detail.description.isEmpty)
        XCTAssertEqual(detail.authors, ["Masaoki Shindou"])
        XCTAssertNil(detail.contentRating)
        let chapters = try await source.chapters(mangaId: CubariFixture.gistID)
        XCTAssertEqual(chapters.count, 48)
        XCTAssertEqual(Set(chapters.compactMap(\.groups).flatMap { $0 }), ["Shueisha"])
        XCTAssertEqual(Set(chapters.map(\.id)).count, 48)
        let calls = await host.transport.recorded()
        XCTAssertEqual(calls.count, 2)
        XCTAssertEqual(Set(calls.map(\.url)).count, 1)
    }

    func testDistinctChapterKeysAndGroupsHaveCollisionSafeIDsAndCredits() async throws {
        let chapters = try await source.chapters(mangaId: CubariFixture.syntheticID)
        XCTAssertEqual(chapters.count, 6)
        XCTAssertEqual(Set(chapters.map(\.id)).count, 6)
        let wire = try validator().validateChapters(await runtime(.chapters, request: ["listingId": CubariFixture.syntheticID]))
        XCTAssertTrue(wire.warnings.isEmpty)
        XCTAssertTrue(wire.value.allSatisfy { $0.language == nil })
        let leading = try XCTUnwrap(chapters.first { $0.number == "001" && $0.groups == ["Group A"] })
        let alternate = try XCTUnwrap(chapters.first { $0.number == "001" && $0.groups == ["Group B"] })
        XCTAssertNotEqual(leading.id, alternate.id)
        XCTAssertNotNil(leading.date)
        XCTAssertEqual(leading.title, "Leading zero")
        let first = try await source.pageURLs(chapterId: leading.id, preferDataSaver: false)
        let other = try await source.pageURLs(chapterId: alternate.id, preferDataSaver: true)
        XCTAssertEqual(first.map(\.absoluteString), ["https://pages.public.example/first.jpg", "https://other.public.example/second.webp"])
        XCTAssertEqual(other.map(\.absoluteString), ["https://pages.public.example/alternate.jpg"])
        for (number, filename) in [("1", "distinct.jpg"), ("a/b", "collision-one.jpg"), ("a", "collision-two.jpg")] {
            let chapter = try XCTUnwrap(chapters.first { $0.number == number })
            let pages = try await source.pageURLs(chapterId: chapter.id, preferDataSaver: false)
            XCTAssertEqual(pages.map(\.absoluteString), ["https://pages.public.example/" + filename])
        }
    }

    func testCapturedGistPagesKeepFullArrayAndPublicUndeclaredOrigin() async throws {
        let chapters = try await source.chapters(mangaId: CubariFixture.gistID)
        let first = try XCTUnwrap(chapters.first { $0.number == "1" })
        let pages = try await source.pageURLs(chapterId: first.id, preferDataSaver: false)
        XCTAssertEqual(pages.count, 55)
        XCTAssertEqual(Set(pages.compactMap(\.host)), ["blogger.googleusercontent.com"])
        XCTAssertTrue(pages.first?.absoluteString.hasSuffix("/01.jpg") == true)
        XCTAssertTrue(pages.last?.absoluteString.hasSuffix("/55.jpg") == true)
    }

    func testCapturedImgurProxyPagesKeepObjectOrderAndOnlyRequestCubari() async throws {
        let chapters = try await source.chapters(mangaId: CubariFixture.imgurID)
        XCTAssertEqual(chapters.count, 2)
        XCTAssertEqual(chapters.first?.groups, ["Imgur"])
        let pages = try await source.pageURLs(chapterId: XCTUnwrap(chapters.first).id, preferDataSaver: false)
        XCTAssertEqual(pages.count, 57)
        XCTAssertEqual(pages.prefix(2).map(\.absoluteString), ["https://i.imgur.com/euuC2vB.png", "https://i.imgur.com/iVQan50.png"])
        let calls = await host.transport.recorded()
        XCTAssertEqual(calls.count, 3)
        XCTAssertEqual(calls.last?.url, "https://cubari.moe/read/api/imgur/chapter/SYGeZwq/")
        XCTAssertTrue(calls.allSatisfy { URL(string: $0.url)?.host == "cubari.moe" })
    }

    func testBothProxyPrefixesAndSameOriginAbsoluteProxyAreSupported() async throws {
        let chapter = try CubariFixture.chapterID(chapter: "2", group: "proxy")
        for path in ["/proxy/api/imgur/chapter/SYGeZwq/", "/read/api/imgur/chapter/SYGeZwq/",
                     "https://cubari.moe/read/api/imgur/chapter/SYGeZwq/"] {
            try await setSyntheticPages(path)
            let pages = try await source.pageURLs(chapterId: chapter, preferDataSaver: false)
            XCTAssertEqual(pages.count, 57)
        }
    }

    func testProxyCannotEscapeOriginPathOrKindAllowlist() async throws {
        let chapter = try CubariFixture.chapterID(chapter: "2", group: "proxy")
        let paths = ["https://evil.test/read/api/imgur/chapter/x/", "//evil.test/read/api/imgur/chapter/x/",
                     "https://cubari.moe.evil.test/read/api/imgur/chapter/x/", "/proxy/api/nhentai/chapter/123/",
                     "/read/api/nhentai/chapter/123/", "/read/api/gist/series/abc/", "/read/api/imgur/chapter/../",
                     "/read/api/imgur/chapter/%2e%2e/", "/read/api/imgur/chapter/x/?redirect=evil", "/other/path/",
                     "http://cubari.moe/read/api/imgur/chapter/x/", "https://user@cubari.moe/read/api/imgur/chapter/x/"]
        for path in paths {
            try await setSyntheticPages(path)
            let before = await host.transport.recorded().count
            await assertSourceError(.invocation(.invalidResponse)) {
                _ = try await source.pageURLs(chapterId: chapter, preferDataSaver: false)
            }
            let after = await host.transport.recorded().count
            XCTAssertEqual(after - before, 1, "Proxy request escaped: \(path)")
        }
    }

    func testMalformedPageEntryRefusesWholeChapter() async throws {
        let chapter = try CubariFixture.chapterID(chapter: "2", group: "proxy")
        for invalid: Any in [NSNull(), 7, ["src": 9], ["description": "missing src"], ""] {
            try await setSyntheticPages(["https://public.example/good.jpg", invalid])
            await assertSourceError(.invocation(.invalidResponse)) {
                _ = try await source.pageURLs(chapterId: chapter, preferDataSaver: false)
            }
        }
        try await setSyntheticPages(["pages": []])
        await assertSourceError(.invocation(.invalidResponse)) {
            _ = try await source.pageURLs(chapterId: chapter, preferDataSaver: false)
        }
    }

    func testEmptyPagesRemainAValidEmptyChapter() async throws {
        try await setSyntheticPages([])
        let pages = try await source.pageURLs(chapterId: CubariFixture.chapterID(chapter: "2", group: "proxy"), preferDataSaver: false)
        XCTAssertTrue(pages.isEmpty)
    }

    func testMissingChapterOrGroupDoesNotFallBackToAnotherRelease() async throws {
        for (chapter, group) in [("missing", "proxy"), ("001", "missing")] {
            await assertSourceError(.invocation(.invalidResponse)) {
                _ = try await source.pageURLs(chapterId: CubariFixture.chapterID(chapter: chapter, group: group), preferDataSaver: false)
            }
        }
    }

    func testHostRefusesWholeListForInsecureAndCredentialAssets() async throws {
        let chapter = try CubariFixture.chapterID(chapter: "2", group: "proxy")
        for invalid in ["http://public.example/page.jpg", "file:///tmp/page.jpg", "data:image/png;base64,AA==",
                        "https://user:pass@public.example/page.jpg"] {
            try await setSyntheticPages(["https://public.example/good.jpg", invalid])
            await assertSourceError(.invocation(.invalidResponse)) {
                _ = try await source.pageURLs(chapterId: chapter, preferDataSaver: false)
            }
        }
    }

    func testOpenAssetsFlagIsRequiredForUndeclaredCoverAndPages() async throws {
        var object = try XCTUnwrap(declarationJSON)
        var network = try XCTUnwrap(object["network"] as? [String: Any])
        network["openAssetOrigins"] = false
        object["network"] = network
        let restricted = try makeSource(object: object)
        let value = try await runtime(.search, request: ["query": "https://cubari.moe/read/gist/synthetic/",
                                                       "page": ["cursor": NSNull(), "limit": 10]], using: restricted)
        let page = try validator(restricted).validateListingPage(value)
        XCTAssertNil(page.items.first?.coverURL)
        XCTAssertEqual(page.warnings.count, 1)
        await assertSourceError(.invocation(.invalidResponse)) {
            _ = try await restricted.pageURLs(chapterId: CubariFixture.chapterID(chapter: "001", group: "a/b"), preferDataSaver: false)
        }
    }

    func testUnknownRatingStaysUnknownWhenAdultFilterIsOff() async throws {
        let filtered = try makeSource(showAdultContent: false)
        let results = try await filtered.search(title: "https://cubari.moe/read/gist/synthetic/", limit: 10, offset: 0)
        XCTAssertTrue(results.isEmpty)
        let value = try await runtime(.search, request: ["query": "https://cubari.moe/read/gist/synthetic/",
                                                        "page": ["cursor": NSNull(), "limit": 10]])
        let wire = try validator().validateListingPage(value)
        XCTAssertEqual(wire.items.count, 1)
        XCTAssertNil(wire.items.first?.contentRating)
        let detail = try await filtered.mangaDetail(id: CubariFixture.syntheticID)
        XCTAssertNil(detail.contentRating)
        XCTAssertEqual(filtered.declaration.adult, .mixed)
    }

    func testWebURLIsActualReaderURLAndPerformsNoRequest() async throws {
        let url = try await source.webURL(forManga: CubariFixture.gistID)
        XCTAssertEqual(url?.absoluteString, "https://cubari.moe/read/\(CubariFixture.gistID)/")
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.isEmpty)
        await assertSourceError(.invocation(.invalidRequest)) {
            _ = try await source.webURL(forManga: "nhentai/123")
        }
    }

    func testEngineRegistersConfiguredExport() async {
        do {
            let value = try await runtime(.webURL, request: ["listingId": CubariFixture.syntheticID])
            XCTAssertEqual((value as? [String: String])?["url"], "https://cubari.moe/read/gist/synthetic/")
        } catch {
            XCTFail("Configured Cubari export did not run: \(error)")
        }
    }

    func testMalformedSeriesAndNonJSONAreErrors() async throws {
        for body in ["not JSON", "null", "[]", "{}", #"{"title":"Missing groups","chapters":{}}"#] {
            await host.transport.setBody(body)
            await assertSourceError(.invocation(.invalidResponse)) { _ = try await source.mangaDetail(id: CubariFixture.syntheticID) }
        }
    }

    func testHTTPStatusesAndRateLimitRemainFailures() async throws {
        for status in [404, 500, 503] {
            await host.transport.setStatus(status)
            await assertSourceError(.http(status: status)) { _ = try await source.mangaDetail(id: CubariFixture.syntheticID) }
        }
        await host.transport.setStatus(429)
        await assertSourceError(.rateLimited(retryAfterSeconds: 17)) { _ = try await source.mangaDetail(id: CubariFixture.syntheticID) }
    }

    func testMissingConfigurationAndForgedIDsMakeNoRequests() async throws {
        var object = try XCTUnwrap(declarationJSON)
        object["configuration"] = [:]
        let unconfigured = try makeSource(object: object)
        await assertSourceError(.invocation(.invalidRequest)) { _ = try await unconfigured.popular(limit: 10, offset: 0) }
        for chapterID in ["forged", "c1:AAAA", try CubariFixture.chapterID(kind: "nhentai", chapter: "1", group: "1")] {
            await assertSourceError(.invocation(.invalidRequest)) {
                _ = try await source.pageURLs(chapterId: chapterID, preferDataSaver: false)
            }
        }
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.isEmpty)
    }

    func testConfigurationChangesSiteWithoutChangingEngine() async throws {
        var object = try XCTUnwrap(declarationJSON)
        object["configuration"] = ["baseURL": "https://synthetic.test", "featuredSeries": ["https://synthetic.test/read/gist/custom/"]]
        object["network"] = ["httpOrigins": ["https://synthetic.test"], "browserOrigins": ["https://synthetic.test"],
                             "assetOrigins": ["https://synthetic.test"], "openAssetOrigins": true]
        let configured = try makeSource(object: object)
        let results = try await configured.popular(limit: 10, offset: 0)
        XCTAssertEqual(results.map(\.id), ["gist/custom"])
        let url = try await configured.webURL(forManga: "gist/custom")
        XCTAssertEqual(url?.absoluteString, "https://synthetic.test/read/gist/custom/")
        let calls = await host.transport.recorded()
        XCTAssertEqual(calls.map(\.url), ["https://synthetic.test/read/api/gist/series/custom/"])
    }

    func testOpenAssetsDoNotOpenHTTPOrBrowserOrigins() async throws {
        var object = try XCTUnwrap(declarationJSON)
        object["configuration"] = ["baseURL": "https://evil.test", "featuredSeries": ["https://evil.test/read/gist/custom/"]]
        let configured = try makeSource(object: object)
        await assertSourceError(.invocation(.policyDenied)) { _ = try await configured.popular(limit: 10, offset: 0) }
        await assertSourceError(.invocation(.invalidResponse)) { _ = try await configured.webURL(forManga: "gist/custom") }
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.isEmpty)
    }
}
