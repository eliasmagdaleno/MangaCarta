import CryptoKit
import XCTest
@testable import MangaCarta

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

    func send(_ request: URLRequest) async throws -> HostHTTPTransportResponse {
        let url = try XCTUnwrap(request.url)
        calls.append(Call(method: request.httpMethod ?? "GET", url: url.absoluteString,
                          referer: request.value(forHTTPHeaderField: "Referer")))
        let html: String
        if url.host == "synthetic.test" {
            html = #"<div class="page-item-detail"><a href="https://synthetic.test/comics/sample/"><img src="https://synthetic.test/cover.jpg"></a><h3><a href="https://synthetic.test/comics/sample/">Synthetic Sample</a></h3></div>"#
        } else {
            let file: String
            let requestPath = url.absoluteString.split(separator: "?", maxSplits: 1).first
            let trailingSlash = requestPath?.hasSuffix("/") == true && url.path != "/"
            let path = url.path + (trailingSlash ? "/" : "")
            switch path {
            case "/" where url.query == "s=housewife&post_type=wp-manga": file = "search.html"
            case "/comic/", "/comic/page/2/": file = "popular.html"
            case "/comic/housewife-x-jk/": file = "detail.html"
            case "/comic/housewife-x-jk/ajax/chapters/": file = "chapters.html"
            case "/comic/housewife-x-jk/chapter-40-1/": file = "chapter.html"
            default:
                return HostHTTPTransportResponse(statusCode: 599, url: url, headers: [:], body: Data(),
                                                 connectedPeerAddress: "93.184.216.34")
            }
            html = try MadaraFixture.text(file)
        }
        return HostHTTPTransportResponse(statusCode: 200, url: url, headers: ["Content-Type": "text/html"],
                                         body: Data(html.utf8), connectedPeerAddress: "93.184.216.34")
    }

    func recorded() -> [Call] { calls }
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
    }

    func testAjaxChaptersPostWithRefererAndPreserveNumberOrder() async throws {
        let chapters = try await source.chapters(mangaId: "housewife-x-jk")
        XCTAssertEqual(chapters.first?.number, "40.1")
        XCTAssertEqual(chapters.dropFirst().first?.number, "40")
        let calls = await host.transport.recorded()
        let post = try XCTUnwrap(calls.first { $0.method == "POST" })
        XCTAssertTrue(post.url.hasSuffix("/comic/housewife-x-jk/ajax/chapters/"))
        XCTAssertEqual(post.referer, "https://lilymanga.net/comic/housewife-x-jk/")
    }

    func testPagesTrimImageURLsAndPagingCursorRequestsNextPage() async throws {
        let pages = try await source.pageURLs(chapterId: "housewife-x-jk/chapter-40-1", preferDataSaver: false)
        XCTAssertTrue(pages.first?.absoluteString.hasPrefix("https://lilymanga.net/wp-content/uploads/WP-manga/data/") == true)
        XCTAssertFalse(pages.first?.absoluteString.hasPrefix(" ") == true)
        _ = try await source.popular(limit: 10, offset: 0)
        let second = try await source.popular(limit: 10, offset: 10)
        XCTAssertFalse(second.isEmpty)
        let calls = await host.transport.recorded()
        XCTAssertTrue(calls.contains { $0.url.hasSuffix("/comic/page/2/") })
    }

    func testSameEngineWorksWithSyntheticBaseURLAndDirectory() async throws {
        var synthetic = try XCTUnwrap(declarationJSON)
        synthetic["localId"] = "synthetic"
        synthetic["name"] = "Synthetic Madara"
        synthetic["network"] = ["httpOrigins": ["https://synthetic.test"],
                                "assetOrigins": ["https://synthetic.test"]]
        synthetic["configuration"] = ["baseURL": "https://synthetic.test", "directory": "comics"]
        let declaration = try makeDeclaration(synthetic, id: "77777777-7777-4777-8777-777777777777:synthetic")
        let lifecycle = SourceLifecycleRegistry()
        try lifecycle.register(declaration)
        let secondSource = ExtensionSource(declaration: declaration, script: MadaraFixture.script,
                                           isNSFW: false, lifecycle: lifecycle, host: host,
                                           showAdultContent: { true })
        let matches = try await secondSource.search(title: "sample", limit: 10, offset: 0)
        XCTAssertEqual(matches.first?.id, "sample")
        XCTAssertEqual(matches.first?.title, "Synthetic Sample")
        XCTAssertTrue(matches.first?.coverURL?.absoluteString.hasPrefix("https://synthetic.test/") == true)
    }
}
