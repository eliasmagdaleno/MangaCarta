import XCTest
import SwiftUI
import UIKit
@testable import Etoki

// All authority in these tests goes through the real declaration validator.
func imageRefererDeclaration(source: String = "repo:site", origin: String = "https://site.test",
                             destinations: [String] = ["https://cdn.test"], covers: Bool? = nil) throws -> SourceDeclaration {
    var referer: [String: Any] = ["origin": origin, "destinations": destinations]
    if let covers { referer["covers"] = covers }
    let raw: [String: Any] = [
        "localId": "site", "name": "Site", "engine": "fixture", "configuration": [:], "adult": "none",
        "capabilities": ["search": true, "popular": true, "detail": true, "chapters": true, "pages": true],
        "languages": ["mode": "fixed", "values": ["en"]],
        "network": ["httpOrigins": ["https://site.test", "https://second.test"],
                    "assetOrigins": ["https://cdn.test", "https://other.test", "https://a1.mangadex.network"],
                    "imageReferer": referer],
        "hostAPI": ["minimum": covers == nil ? "1.6" : "1.7", "maximumExclusive": "2.0"]
    ]
    return try SourceDeclarationValidator.validate(json: JSONSerialization.data(withJSONObject: raw),
                                                             qualifiedId: QualifiedSourceID(rawValue: source)).get()
}

func imageRefererFixture(source: String = "repo:site", origin: String = "https://site.test",
                         destinations: [String] = ["https://cdn.test"], covers: Bool? = nil) throws -> PageImagePolicy {
    let declaration = try imageRefererDeclaration(source: source, origin: origin, destinations: destinations, covers: covers)
    return PageImagePolicy(sourceID: declaration.qualifiedId, referer: try XCTUnwrap(declaration.network.imageReferer))
}

actor RefererRequestFetcher: URLSessionDataFetching {
    private(set) var requests: [URLRequest] = []
    var fail = false
    let peer: String?
    let status: Int
    let resource: URLSessionResourceFetchType

    init(peer: String? = "93.184.216.34", status: Int = 200, resource: URLSessionResourceFetchType = .networkLoad) {
        self.peer = peer
        self.status = status
        self.resource = resource
    }
    let data = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")!

    func fetch(_ request: URLRequest) async throws -> URLSessionFetchResult {
        requests.append(request)
        if fail { throw URLError(.notConnectedToInternet) }
        return URLSessionFetchResult(data: data,
            response: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!,
            connectedPeerAddress: peer, resourceFetchType: resource)
    }

    func setFail(_ value: Bool) { fail = value }
}

final class ImageRefererTests: XCTestCase {
    private let url = URL(string: "https://cdn.test/page.png")!

    private func cache(_ fetcher: RefererRequestFetcher, directory: URL? = nil) -> ImageCache {
        ImageCache(directory: directory ?? makeTestDirectory("ImageRefererTests").appendingPathComponent(UUID().uuidString),
                   resolver: PublicImageResolver(), sessionFetcher: fetcher)
    }

    private func assertLoad(_ cache: ImageCache, url: URL, policy: PageImagePolicy? = nil,
                            succeeds: Bool = true, file: StaticString = #filePath, line: UInt = #line) async {
        let image = await cache.loadImage(for: url, pagePolicy: policy)
        XCTAssertEqual(image != nil, succeeds, file: file, line: line)
    }

    func testNetworkSendsOnlyDeclaredRefererToExactDestination() async throws {
        let fetcher = RefererRequestFetcher()
        let cache = cache(fetcher)
        let policy = try imageRefererFixture()
        for address in ["https://cdn.test/page.png", "https://sub.cdn.test/page.png", "https://cdn.test:444/page.png",
                        "https://other.test/page.png", "https://cdn.test:443/second.png"] {
            await assertLoad(cache, url: URL(string: address)!, policy: policy)
        }
        let requests = await fetcher.requests
        XCTAssertEqual(requests.map { $0.value(forHTTPHeaderField: "Referer") },
                       ["https://site.test/", nil, nil, nil, "https://site.test/"])
        for request in requests {
            XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))
            XCTAssertNil(request.value(forHTTPHeaderField: "Origin"))
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            XCTAssertFalse(request.httpShouldHandleCookies)
        }
    }

    func testMemoryPeekAndPrefetchIsolateSourceAndEntirePolicy() async throws {
        let fetcher = RefererRequestFetcher()
        let cache = cache(fetcher)
        let first = try imageRefererFixture()
        let otherSource = try imageRefererFixture(source: "different:site")
        let otherOrigin = try imageRefererFixture(origin: "https://second.test")
        let otherDestinations = try imageRefererFixture(destinations: ["https://cdn.test", "https://other.test"])
        await assertLoad(cache, url: url, policy: first)
        XCTAssertNotNil(cache.image(for: url, pagePolicy: first))
        for policy in [otherSource, otherOrigin, otherDestinations] {
            XCTAssertNil(cache.image(for: url, pagePolicy: policy))
            await cache.prefetchAwaitable([url], pagePolicy: policy)
            XCTAssertNotNil(cache.image(for: url, pagePolicy: policy))
        }
        XCTAssertNil(cache.image(for: url))
        await assertLoad(cache, url: url) // policy removal / cover
        let requests = await fetcher.requests
        XCTAssertEqual(requests.count, 5)
        XCTAssertEqual(requests.map { $0.value(forHTTPHeaderField: "Referer") },
                       ["https://site.test/", "https://site.test/", "https://second.test/", "https://site.test/", nil])
    }

    func testOfflineDiskDoesNotFallBackToLegacyOrOtherSource() async throws {
        let directory = makeTestDirectory("ImageRefererDisk").appendingPathComponent(UUID().uuidString)
        let onlineFetcher = RefererRequestFetcher()
        let online = cache(onlineFetcher, directory: directory)
        let first = try imageRefererFixture()
        await assertLoad(online, url: url)
        let offlineFetcher = RefererRequestFetcher()
        await offlineFetcher.setFail(true)
        let offline = cache(offlineFetcher, directory: directory)
        await assertLoad(offline, url: url, policy: first, succeeds: false)
        await assertLoad(online, url: url, policy: first)
        let restarted = cache(offlineFetcher, directory: directory)
        await assertLoad(restarted, url: url, policy: first)
        await assertLoad(restarted, url: url, policy: try imageRefererFixture(source: "another:source"), succeeds: false)
        await assertLoad(restarted, url: url, policy: try imageRefererFixture(origin: "https://second.test"), succeeds: false)
        await assertLoad(restarted, url: url)
    }

    func testEquivalentPolicyUsesSameIdentityButEveryChangeDoesNot() throws {
        let first = try imageRefererFixture(destinations: ["https://other.test", "https://cdn.test"])
        let same = try imageRefererFixture(origin: "HTTPS://SITE.TEST:443/",
                                          destinations: ["https://cdn.test:443/", "https://other.test/"])
        XCTAssertEqual(ImageCache.identity(for: url, pagePolicy: first), ImageCache.identity(for: url, pagePolicy: same))
        XCTAssertNotEqual(ImageCache.identity(for: url), ImageCache.identity(for: url, pagePolicy: first))
        XCTAssertNotEqual(ImageCache.key(for: url), ImageCache.key(for: url, pagePolicy: first))
        let file = URL(fileURLWithPath: "/fixture/page.png")
        XCTAssertEqual(ImageCache.identity(for: file, pagePolicy: first), file.absoluteString)
        XCTAssertEqual(ImageCache.key(for: file, pagePolicy: first), ImageCache.key(for: file))
        XCTAssertNil(first.referer(for: file))
    }
}

private final class RefererReaderSource: MangaSource {
    let id = "repo:site"
    let name = "Site"
    var pageImagePolicy: PageImagePolicy?
    let urls = [URL(string: "https://cdn.test/reader.png")!]
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { urls }
    func chapters(mangaId: String) async throws -> [Chapter] { [] }
    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
    func mangaDetail(id: String) async throws -> MangaDetail { throw SourceError.unsupported("detail") }
}

@MainActor
final class ImageRefererReaderTests: XCTestCase {
    private let chapter = Chapter(id: "one", number: "1", title: nil, date: nil)
    private let manga = Manga(id: "title", sourceId: "repo:site", title: "Title", description: "",
                              status: "ongoing", year: nil, coverURL: nil, malId: nil)

    private func cache(_ fetcher: RefererRequestFetcher) -> ImageCache {
        ImageCache(directory: makeTestDirectory("RefererReader").appendingPathComponent(UUID().uuidString),
                   resolver: PublicImageResolver(), sessionFetcher: fetcher)
    }

    private func waitForRequests(_ fetcher: RefererRequestFetcher, count: Int = 1) async -> Bool {
        for _ in 0..<300 {
            if await fetcher.requests.count >= count { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }

    func testProductionPrefetchClosureUsesInjectedCacheAndCapturedSourcePolicy() async throws {
        let fetcher = RefererRequestFetcher()
        let imageCache = cache(fetcher)
        let source = RefererReaderSource()
        source.pageImagePolicy = try imageRefererFixture()
        let vm = ReaderViewModel(manga: manga, chapter: chapter, chapters: [chapter], initialPosition: ReadingPosition(page: 0),
                                 source: source, imageCache: imageCache)
        source.pageImagePolicy = try imageRefererFixture(origin: "https://second.test")
        await vm.begin()
        let requested = await waitForRequests(fetcher)
        XCTAssertTrue(requested)
        let requests = await fetcher.requests
        XCTAssertEqual(requests.first?.value(forHTTPHeaderField: "Referer"), "https://site.test/")
        XCTAssertEqual(vm.pageImagePolicy?.referer?.origin, "https://site.test")
        XCTAssertEqual(vm.pages, source.urls.map(ReaderPage.image))
    }

    func testUncachedPagedAndWebtoonRenderAndPrefetchCarrySamePolicy() async throws {
        for mode in [ReadingMode.leftToRight, .vertical] {
            let source = RefererReaderSource()
            source.pageImagePolicy = try imageRefererFixture()
            let preload = RefererRequestFetcher()
            let rendered = RefererRequestFetcher()
            // Distinct cold caches force each production path to fetch independently, so preload
            // cannot mask a missing policy in a reader branch. The real app injects one graph cache.
            let preloadCache = cache(preload)
            let renderedCache = cache(rendered)
            let directory = makeTestDirectory("RefererReaderGraph").appendingPathComponent(UUID().uuidString)
            let graph = AppComposition(defaults: makeTestDefaults("RefererReaderGraph"), directory: directory,
                                       registry: SourceRegistry(sources: [source]), analyticsTransport: nil)
            graph.readingModes.defaultMode = mode
            let view = ReaderView(manga: manga, chapter: chapter, source: source, imageCache: preloadCache, chapters: [chapter])
                .environmentObject(graph.works).environmentObject(graph.history)
                .environmentObject(graph.readingModes).environmentObject(graph.analytics)
                .environment(\.imageCache, renderedCache)
            let host = UIHostingController(rootView: view)
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene)
            window.rootViewController = host
            window.makeKeyAndVisible()
            defer { window.isHidden = true }
            let preloaded = await waitForRequests(preload)
            let displayed = await waitForRequests(rendered)
            XCTAssertTrue(preloaded, "production preload did not fetch in \(mode)")
            XCTAssertTrue(displayed, "rendered page did not fetch in \(mode)")
            for requests in [await preload.requests, await rendered.requests] {
                XCTAssertFalse(requests.isEmpty)
                XCTAssertTrue(requests.allSatisfy { $0.value(forHTTPHeaderField: "Referer") == "https://site.test/" })
            }
        }
    }

    func testRenderedTaskReloadsSameURLWhenPolicyChangesAndWhenRemoved() async throws {
        let fetcher = RefererRequestFetcher()
        let imageCache = cache(fetcher)
        let url = URL(string: "https://cdn.test/task.png")!
        func view(_ policy: PageImagePolicy?) -> AnyView {
            AnyView(CachedAsyncImage(url: url, pagePolicy: policy) { phase in
                if case .success(let image) = phase { image } else { Color.clear }
            }.environment(\.imageCache, imageCache))
        }
        let host = UIHostingController(rootView: view(try imageRefererFixture()))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let first = await waitForRequests(fetcher)
        XCTAssertTrue(first)
        host.rootView = view(try imageRefererFixture(origin: "https://second.test"))
        let second = await waitForRequests(fetcher, count: 2)
        XCTAssertTrue(second)
        host.rootView = view(nil)
        let third = await waitForRequests(fetcher, count: 3)
        XCTAssertTrue(third)
        let requests = await fetcher.requests
        XCTAssertEqual(requests.map { $0.value(forHTTPHeaderField: "Referer") }, ["https://site.test/", "https://second.test/", nil])
    }

    func testExtensionExposesPolicyThroughProtocolAndDisabledInvocationIsUnavailable() async throws {
        let declaration = try imageRefererDeclaration()
        let lifecycle = SourceLifecycleRegistry()
        try lifecycle.register(declaration)
        let adapter: any MangaSource = ExtensionSource(declaration: declaration,
            script: "registerEngine('fixture', {invoke: function() {return {ok:true,value:{items:[{url:'https://cdn.test/a.png'}]}};}});",
            isNSFW: false, lifecycle: lifecycle, host: FixtureSourceHost(site: PortFixtures.weebCentralSite))
        XCTAssertEqual(adapter.pageImagePolicy?.sourceID.rawValue, "repo:site")
        XCTAssertEqual(adapter.pageImagePolicy?.referer(for: URL(string: "https://cdn.test/a.png")!), "https://site.test/")
        let urls = try await adapter.pageURLs(chapterId: "one", preferDataSaver: true)
        XCTAssertEqual(urls.map(\.absoluteString), ["https://cdn.test/a.png"])
        try lifecycle.disable(declaration.qualifiedId)
        do {
            _ = try await adapter.pageURLs(chapterId: "one", preferDataSaver: true)
            XCTFail("disabled Source must not invoke")
        } catch let error as ExtensionSourceError {
            guard case .unavailable = error else { return XCTFail("unexpected \(error)") }
        }
    }

    func testPageHeadersRemainReservedUnder16() throws {
        let validator = ExtensionDomainValidator(assetOrigins: ["https://cdn.test"],
                                                 hostAPIVersion: HostAPIVersion(major: 1, minor: 6))
        XCTAssertThrowsError(try validator.validatePages(["items": [["url": "https://cdn.test/a.png",
                                                                    "headers": ["Referer": "https://site.test/"]]]]))
        XCTAssertEqual(try validator.validatePages(["items": [["url": "https://cdn.test/a.png", "headers": [String: String]()]]]).value.count, 1)
    }
}

extension ImageRefererReaderTests {
    func testRecreatedRenderedRetryKeepsPolicy() async throws {
        let fetcher = RefererRequestFetcher()
        await fetcher.setFail(true)
        let imageCache = cache(fetcher)
        let policy = try imageRefererFixture()
        let url = URL(string: "https://cdn.test/retry.png")!
        func view(attempt: Int) -> AnyView {
            AnyView(CachedAsyncImage(url: url, pagePolicy: policy) { phase in
                if case .success(let image) = phase { image } else { Color.clear }
            }.id(attempt).environment(\.imageCache, imageCache))
        }
        let host = UIHostingController(rootView: view(attempt: 0))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let failed = await waitForRequests(fetcher)
        XCTAssertTrue(failed)
        await fetcher.setFail(false)
        // Reader page retries recreate CachedAsyncImage with a new reloadToken identity.
        host.rootView = view(attempt: 1)
        let retried = await waitForRequests(fetcher, count: 2)
        XCTAssertTrue(retried)
        let requests = await fetcher.requests
        XCTAssertEqual(requests.map { $0.value(forHTTPHeaderField: "Referer") }, ["https://site.test/", "https://site.test/"])
    }
}

extension ImageRefererTests {
    func testOptedInRequestsStillRefusePrivateMissingCachedPeersAndRedirectResponses() async throws {
        let policy = try imageRefererFixture()
        for fetcher in [RefererRequestFetcher(peer: "127.0.0.1"), RefererRequestFetcher(peer: nil),
                        RefererRequestFetcher(resource: .localCache), RefererRequestFetcher(status: 302)] {
            let cache = cache(fetcher)
            await assertLoad(cache, url: url, policy: policy, succeeds: false)
            XCTAssertNil(cache.image(for: url, pagePolicy: policy))
            let requests = await fetcher.requests
            XCTAssertEqual(requests.count, 1)
        }
    }

    func testFileLoadIgnoresPagePolicyAndDoesNotFetchOrWriteNetworkCache() async throws {
        let fetcher = RefererRequestFetcher()
        let cache = cache(fetcher)
        let file = makeTestDirectory("RefererFile").appendingPathComponent("page-\(UUID().uuidString).png")
        let data = fetcher.data
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        await assertLoad(cache, url: file, policy: try imageRefererFixture())
        XCTAssertNotNil(cache.image(for: file))
        let requests = await fetcher.requests
        XCTAssertTrue(requests.isEmpty)
    }
}

// MARK: - Cover opt-in (Host API 1.7, ADR-0003 Amendment 16)

private final class CoverRefererSource: MangaSource {
    let id: String
    let name = "Cover Site"
    let pageImagePolicy: PageImagePolicy?
    init(id: String, pageImagePolicy: PageImagePolicy?) {
        self.id = id
        self.pageImagePolicy = pageImagePolicy
    }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
    func chapters(mangaId: String) async throws -> [Chapter] { [] }
    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
    func mangaDetail(id: String) async throws -> MangaDetail { throw SourceError.unsupported("detail") }
}

final class CoverRefererPolicyTests: XCTestCase {
    private let url = URL(string: "https://cdn.test/cover.webp")!

    func testCoverPolicyExistsOnlyWhenSourceOptedCoversIn() throws {
        let opted = try imageRefererFixture(covers: true)
        XCTAssertEqual(opted.coverPolicy, opted)
        XCTAssertEqual(opted.coverPolicy?.referer(for: url), "https://site.test/")
        XCTAssertNil(try imageRefererFixture(covers: false).coverPolicy)
        XCTAssertNil(try imageRefererFixture().coverPolicy)
        XCTAssertEqual(CoverRefererSource(id: "a", pageImagePolicy: opted).coverImagePolicy, opted)
        XCTAssertNil(CoverRefererSource(id: "b", pageImagePolicy: try imageRefererFixture()).coverImagePolicy)
        XCTAssertNil(CoverRefererSource(id: "c", pageImagePolicy: nil).coverImagePolicy)
    }

    func testCoversFlagIsPartOfIdentityButUnoptedPolicyKeepsV1Identity() throws {
        let off = try imageRefererFixture(covers: false)
        let absent = try imageRefererFixture()
        let on = try imageRefererFixture(covers: true)
        XCTAssertEqual(ImageCache.identity(for: url, pagePolicy: off), ImageCache.identity(for: url, pagePolicy: absent))
        XCTAssertTrue(ImageCache.identity(for: url, pagePolicy: absent).hasPrefix("15:page-referer-v1"))
        XCTAssertNotEqual(ImageCache.identity(for: url, pagePolicy: on), ImageCache.identity(for: url, pagePolicy: off))
        XCTAssertNotEqual(ImageCache.key(for: url, pagePolicy: on), ImageCache.key(for: url, pagePolicy: off))
        XCTAssertNotEqual(ImageCache.identity(for: url, pagePolicy: on), ImageCache.identity(for: url))
        let otherSource = try imageRefererFixture(source: "other:site", covers: true)
        XCTAssertNotEqual(ImageCache.identity(for: url, pagePolicy: on), ImageCache.identity(for: url, pagePolicy: otherSource))
    }

    @MainActor
    func testRegistryResolvesCoverPolicyByExactSourceIdNeverActiveFallback() throws {
        let opted = CoverRefererSource(id: "repo:site", pageImagePolicy: try imageRefererFixture(covers: true))
        let unopted = CoverRefererSource(id: "repo:pages", pageImagePolicy: try imageRefererFixture(source: "repo:pages"))
        let registry = SourceRegistry(sources: [opted, unopted], defaults: makeTestDefaults("CoverRefererRegistry"))
        XCTAssertEqual(registry.coverImagePolicy(for: "repo:site")?.sourceID.rawValue, "repo:site")
        XCTAssertNil(registry.coverImagePolicy(for: "repo:pages"))
        XCTAssertNil(registry.coverImagePolicy(for: "unknown:source"))
        XCTAssertNil(registry.coverImagePolicy(for: nil))
        XCTAssertNil(registry.coverImagePolicy(for: LocalSource.sourceID))
    }
}

@MainActor
final class CoverRefererRenderTests: XCTestCase {
    private func manga(_ id: String, source: String) -> Manga {
        Manga(id: id, sourceId: source, title: id, description: "", status: "ongoing", year: nil,
              coverURL: URL(string: "https://cdn.test/\(id).webp"), malId: nil)
    }

    func testRailCoversCarryRefererOnlyForOptedSource() async throws {
        let fetcher = RefererRequestFetcher()
        let imageCache = ImageCache(directory: makeTestDirectory("CoverReferer").appendingPathComponent(UUID().uuidString),
                                    resolver: PublicImageResolver(), sessionFetcher: fetcher)
        let registry = SourceRegistry(sources: [
            CoverRefererSource(id: "repo:site", pageImagePolicy: try imageRefererFixture(covers: true)),
            CoverRefererSource(id: "repo:pages", pageImagePolicy: try imageRefererFixture(source: "repo:pages"))
        ], defaults: makeTestDefaults("CoverRefererRender"))
        let items = [manga("opted", source: "repo:site"), manga("pages", source: "repo:pages"),
                     manga("unknown", source: "gone:source")]
        let view = NavigationStack { MangaRail(items: items) }
            .environmentObject(registry)
            .environmentObject(CoverChoiceStore(defaults: makeTestDefaults("CoverRefererRenderChoices"),
                                                works: WorkStore(directory: makeTestDirectory("CoverRefererRender")),
                                                registry: registry))
            .environment(\.imageCache, imageCache)
        let host = UIHostingController(rootView: view)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        for _ in 0..<300 {
            if await fetcher.requests.count >= 3 { break }
            try? await Task.sleep(for: .milliseconds(10))
        }
        let requests = await fetcher.requests
        let referers = Dictionary(uniqueKeysWithValues: requests.map {
            ($0.url!.lastPathComponent, $0.value(forHTTPHeaderField: "Referer") ?? "none")
        })
        XCTAssertEqual(referers, ["opted.webp": "https://site.test/", "pages.webp": "none", "unknown.webp": "none"])
        XCTAssertTrue(requests.allSatisfy { !$0.httpShouldHandleCookies && $0.value(forHTTPHeaderField: "Cookie") == nil })
    }
}
