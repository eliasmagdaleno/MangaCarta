import Foundation
import Testing
import UIKit
@testable import MangaCarta

@Suite final class ServerImageAuthorizationTests: @unchecked Sendable {
    private let directory = TestDirectory("ServerImages")
    deinit { directory.remove() }
    private func fixture(origin: String = "http://192.168.1.20:25600/opds",
                         basic: Bool = true, credential: ServerCredential? = nil) async throws
        -> (ServerStore, ServerCredentialStore, ServerRecord, ServerImageAuthorization) {
        let store = ServerStore(directory: directory.url.appendingPathComponent(UUID().uuidString))
        let credentials = ServerCredentialStore(dataStore: ServerTestSecrets(),
            markerStore: MALInMemoryInstallationMarkerStore(marker: "installed"))
        let record = ServerRecord(name: "Home", catalogURL: URL(string: origin)!,
            authMode: basic ? .basic : .none, username: "reader", allowsCleartext: true)
        try await store.upsert(record)
        if let credential { try await credentials.save(credential, serverID: record.id) }
        return (store, credentials, record, ServerImageAuthorization(store: store, credentials: credentials))
    }

    private func cache(_ authorizer: any ServerRequestAuthorizing,
                       fetcher: any URLSessionDataFetching, directory: URL? = nil) -> ImageCache {
        ImageCache(directory: directory ?? self.directory.url.appendingPathComponent(UUID().uuidString),
            resolver: ServerImageResolver(), sessionFetcher: fetcher, serverAuthorizer: authorizer,
            serverSessionFetcher: fetcher)
    }

    private func policy(_ record: ServerRecord) -> PageImagePolicy {
        PageImagePolicy(sourceID: QualifiedSourceID(rawValue: record.sourceID), referer: nil)
    }

    private func request(_ decision: ServerImageAuthorizationDecision) -> URLRequest? {
        if case .authorized(let request) = decision { return request }
        return nil
    }

    @Test func oneStoreReadPerNetworkLoadAndNoneForMemoryHits() async throws {
        let (store, credentials, record, _) = try await fixture(basic: false)
        let reads = ServerImageRecordsProbe(store: store)
        let authorizer = ServerImageAuthorization(readRecords: { try await reads.records() }, credentials: credentials)
        let fetcher = RefererRequestFetcher(peer: "192.168.1.20")
        let images = cache(authorizer, fetcher: fetcher)
        for _ in 0..<2 { #expect(await images.loadImage(for: record.catalogURL, pagePolicy: policy(record)) != nil) }
        #expect(await reads.count == 1)
        #expect(await images.loadImage(for: record.catalogURL.appendingPathComponent("second"), pagePolicy: policy(record)) != nil)
        #expect(await reads.count == 2)
        try await store.remove(id: record.id)
        #expect(await images.loadImage(for: record.catalogURL.appendingPathComponent("third"), pagePolicy: policy(record)) == nil)
        #expect(await reads.count == 3)
        #expect(await fetcher.requests.count == 2)
    }

    @Test @MainActor func serverSourceIdentityReachesReaderAndCoversWithoutReferer() throws {
        let source = ServerTestFeed.source(transport: ServerFixtureTransport([:]))
        let manga = ServerTestFeed.manga(source)
        let chapter = Chapter(id: "1|/page/{pageNumber}", number: "1", title: nil)
        let reader = ReaderViewModel(manga: manga, chapter: chapter, chapters: [chapter], initialPosition: ReadingPosition(page: 0),
            source: source, imageCache: ImageCache.shared)
        let defaults = TestDefaults("ServerImageIdentity")
        defer { defaults.remove() }
        let registry = SourceRegistry(sources: [], defaults: defaults.defaults)
        registry.setServerSources([source])
        let cover = try #require(registry.coverImagePolicy(for: source.id))
        #expect(reader.pageImagePolicy?.sourceID.rawValue == source.id)
        #expect(cover.sourceID.rawValue == source.id)
        #expect(cover.referer == nil)
        #expect(reader.pageImagePolicy == cover)
        #expect(cover.referer(for: source.record.catalogURL) == nil)
    }

    @Test func otherSourcesCannotAuthorizeOrReadServerImages() async throws {
        let (_, _, record, authorizer) = try await fixture(origin: "https://cdn.test/opds",
            credential: ServerCredential(password: "PRIVATE_PASSWORD", pathKey: nil))
        let fetcher = RefererRequestFetcher()
        let cacheDirectory = directory.url.appendingPathComponent("isolation")
        let images = cache(authorizer, fetcher: fetcher, directory: cacheDirectory)
        let foreign = try imageRefererFixture(source: "untrusted:site")
        let foreignSourceOnly = PageImagePolicy(sourceID: foreign.sourceID, referer: nil)
        let url = URL(string: "https://cdn.test/private.png")!
        #expect(await images.loadImage(for: url, pagePolicy: policy(record)) != nil)
        #expect(images.image(for: url, pagePolicy: policy(record)) != nil)
        #expect(await images.loadImage(for: url, pagePolicy: foreign) == nil)
        await images.prefetchAwaitable([url], pagePolicy: foreign)
        #expect(await fetcher.requests.count == 1)
        #expect(images.image(for: url, pagePolicy: foreign) == nil)
        #expect(images.image(for: url, pagePolicy: foreignSourceOnly) == nil)
        #expect(await images.loadImage(for: url, pagePolicy: foreignSourceOnly) == nil)
        #expect(await images.loadImage(for: url) == nil)
        let restarted = cache(authorizer, fetcher: fetcher, directory: cacheDirectory)
        #expect(await restarted.loadImage(for: url, pagePolicy: foreign) == nil)
        #expect(await restarted.loadImage(for: url, pagePolicy: foreignSourceOnly) == nil)
        #expect(await fetcher.requests.count == 1)
    }

    @Test func corruptStoreDoesNotBlackOutPublicImages() async throws {
        let fileDirectory = directory.url.appendingPathComponent("broken-store")
        try FileManager.default.createDirectory(at: fileDirectory, withIntermediateDirectories: true)
        try Data("broken".utf8).write(to: fileDirectory.appendingPathComponent("servers.json"))
        let credentials = ServerCredentialStore(dataStore: ServerTestSecrets(),
            markerStore: MALInMemoryInstallationMarkerStore(marker: "installed"))
        let authorizer = ServerImageAuthorization(store: ServerStore(directory: fileDirectory), credentials: credentials)
        let fetcher = RefererRequestFetcher()
        let images = cache(authorizer, fetcher: fetcher)
        let foreign = try imageRefererFixture()
        #expect(await images.loadImage(for: URL(string: "https://cdn.test/public.png")!, pagePolicy: foreign) != nil)
        #expect(await fetcher.requests.count == 1)
        #expect(await fetcher.requests.first?.value(forHTTPHeaderField: "Authorization") == nil)
        let server = ServerRecord(name: "Unavailable", catalogURL: URL(string: "https://cdn.test/opds")!)
        #expect(await images.loadImage(for: server.catalogURL, pagePolicy: policy(server)) == nil)
        #expect(await fetcher.requests.count == 1)
    }

    @Test func privateHTTPLoadsOnlyForConfiguredOrigin() async throws {
        let (_, _, record, authorizer) = try await fixture(credential: ServerCredential(password: "SECRET", pathKey: nil))
        let fetcher = RefererRequestFetcher(peer: "192.168.1.20")
        let images = cache(authorizer, fetcher: fetcher)
        let url = record.catalogURL.appendingPathComponent("page.png")
        #expect(await images.loadImage(for: url, pagePolicy: policy(record)) != nil)
        let requests = await fetcher.requests
        #expect(requests.count == 1)
        #expect(requests.first?.value(forHTTPHeaderField: "Authorization") == "Basic " + Data("reader:SECRET".utf8).base64EncodedString())
        #expect(requests.first?.httpShouldHandleCookies == false)
        let ordinary = cache(NoServerImageAuthorization(), fetcher: fetcher)
        #expect(await ordinary.loadImage(for: url, pagePolicy: policy(record)) == nil)
        for address in ["http://192.168.1.20:25601/page", "https://192.168.1.20:25600/page", "http://192.168.1.21:25600/page"] {
            #expect(await images.loadImage(for: URL(string: address)!, pagePolicy: policy(record)) == nil)
        }
        #expect(await fetcher.requests.count == 1)
    }

    @Test func missingCredentialsNeverFallBackEvenOnPublicHTTPS() async throws {
        let (_, _, record, authorizer) = try await fixture(origin: "https://cdn.test/opds")
        let fetcher = RefererRequestFetcher()
        let images = cache(authorizer, fetcher: fetcher)
        #expect(await images.loadImage(for: record.catalogURL, pagePolicy: policy(record)) == nil)
        #expect(await authorizer.needsSignIn.contains(record.id))
        #expect(await fetcher.requests.isEmpty)
        let token = URL(string: "https://other.test/{key}/image")!
        #expect(await images.loadImage(for: token) == nil)
        #expect(await fetcher.requests.isEmpty)
    }

    @Test func keySubstitutionNeverChangesCacheIdentityOrPrefetch() async throws {
        let (_, credentials, record, authorizer) = try await fixture(basic: false,
            credential: ServerCredential(password: nil, pathKey: "FIRST_SECRET"))
        let fetcher = RefererRequestFetcher(peer: "192.168.1.20")
        let cacheDirectory = directory.url.appendingPathComponent(UUID().uuidString)
        let images = cache(authorizer, fetcher: fetcher, directory: cacheDirectory)
        let url = URL(string: "http://192.168.1.20:25600/{key}/page?apiKey=%7bkey%7d")!
        await images.prefetchAwaitable([url], pagePolicy: policy(record))
        #expect(images.image(for: url, pagePolicy: policy(record)) != nil)
        let first = try #require(await fetcher.requests.first)
        #expect(first.url?.path == "/FIRST_SECRET/page")
        #expect(URLComponents(url: first.url!, resolvingAgainstBaseURL: true)?.queryItems?.first?.value == "FIRST_SECRET")
        #expect(first.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(images.image(for: first.url!, pagePolicy: policy(record)) == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: cacheDirectory.path) == [ImageCache.key(for: url, pagePolicy: policy(record))])
        try await credentials.save(ServerCredential(password: nil, pathKey: "SECOND_SECRET"), serverID: record.id)
        let restarted = cache(authorizer, fetcher: fetcher, directory: cacheDirectory)
        #expect(await restarted.loadImage(for: url, pagePolicy: policy(record)) != nil)
        #expect(await fetcher.requests.count == 1)
        #expect(!ImageCache.identity(for: url, pagePolicy: policy(record)).contains("SECRET"))
    }

    @Test func missingPathKeyNeverSendsAPlaceholder() async throws {
        let (_, _, record, authorizer) = try await fixture(origin: "https://cdn.test/opds", basic: false)
        let fetcher = RefererRequestFetcher()
        let images = cache(authorizer, fetcher: fetcher)
        for path in ["/{key}/page", "/cover?apiKey=%7Bkey%7D"] {
            #expect(await images.loadImage(for: URL(string: "https://cdn.test" + path)!, pagePolicy: policy(record)) == nil)
        }
        #expect(await fetcher.requests.isEmpty)
        #expect(await authorizer.needsSignIn.contains(record.id))
    }

    @Test func eachConfiguredOriginUsesItsOwnCredentials() async throws {
        let (store, _, first, authorizer) = try await fixture(credential: ServerCredential(password: "FIRST", pathKey: nil))
        let second = ServerRecord(name: "Other", catalogURL: URL(string: "https://second.test/opds")!)
        try await store.upsert(second)
        let authorized = try #require(request(await authorizer.authorization(for: second.catalogURL, sourceID: policy(second).sourceID)))
        #expect(authorized.url == second.catalogURL)
        #expect(authorized.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(request(await authorizer.authorization(for: first.catalogURL, sourceID: policy(first).sourceID))?.value(forHTTPHeaderField: "Authorization")
            == "Basic " + Data("reader:FIRST".utf8).base64EncodedString())
    }

    @Test func signInResponsesFailCleanly() async throws {
        for status in [401, 403] {
            let (_, _, record, authorizer) = try await fixture(credential: ServerCredential(password: "secret", pathKey: nil))
            let fetcher = RefererRequestFetcher(peer: "192.168.1.20", status: status)
            let images = cache(authorizer, fetcher: fetcher)
            #expect(await images.loadImage(for: record.catalogURL, pagePolicy: policy(record)) == nil)
            #expect(await authorizer.needsSignIn.contains(record.id))
            #expect(await fetcher.requests.count == 1)
            #expect(images.image(for: record.catalogURL, pagePolicy: policy(record)) == nil)
        }
    }

    @Test func serverImagesNeverReportAndRetainSourceRefererKeys() async throws {
        let (_, _, record, authorizer) = try await fixture(origin: "https://cdn.test/opds", basic: false,
            credential: ServerCredential(password: nil, pathKey: "REPORT_SECRET"))
        let fetcher = RefererRequestFetcher(peer: "10.0.0.2")
        let reports = ServerImageReportProbe()
        let images = ImageCache(directory: directory.url.appendingPathComponent("reports"),
            serverAuthorizer: authorizer, serverSessionFetcher: fetcher, reporter: reports)
        let url = URL(string: "https://cdn.test/{key}/page")!
        let target = ImageLoadReportTarget(sourceID: QualifiedSourceID(rawValue: "repo:site"),
            endpoint: URL(string: "https://reports.test/report")!, origins: ["https://cdn.test"])
        let first = try imageRefererFixture(source: record.sourceID)
        let second = try imageRefererFixture(source: record.sourceID, destinations: ["https://cdn.test", "https://other.test"])
        #expect(await images.loadImage(for: url, reportTarget: target, pagePolicy: first) != nil)
        #expect(images.image(for: url, pagePolicy: second) == nil)
        await images.prefetchAwaitable([url], reportTarget: target, pagePolicy: second)
        #expect(images.image(for: url, pagePolicy: second) != nil)
        #expect(images.image(for: url) == nil)
        #expect(reports.count == 0)
        #expect(await fetcher.requests.count == 2)
        #expect(await fetcher.requests.allSatisfy { $0.value(forHTTPHeaderField: "Referer") == "https://site.test/" })
    }

    @Test func authorizedImagesKeepBytePixelAndResponseGuards() async throws {
        let (_, _, record, authorizer) = try await fixture(basic: false)
        let oversized = oversizedBitmap()
        #expect(!ImageCache.withinPixelLimit(oversized))
        let png = RefererRequestFetcher().data
        for (index, response) in [
            ServerImageResponseFetcher(bytes: oversized),
            ServerImageResponseFetcher(bytes: png + Data(repeating: 0, count: ImageCache.maximumImageBytes)),
            ServerImageResponseFetcher(bytes: png, finalURL: URL(string: "http://evil.local/image")!),
            ServerImageResponseFetcher(bytes: png, resource: .localCache),
            ServerImageResponseFetcher(bytes: png, status: 500)
        ].enumerated() {
            let probe = ServerImageDecodeProbe()
            let images = ImageCache(directory: directory.url.appendingPathComponent("limits-\(index)"),
                serverAuthorizer: authorizer, serverSessionFetcher: response, decoder: { probe.decode($0) })
            #expect(await images.loadImage(for: record.catalogURL, pagePolicy: policy(record)) == nil)
            #expect(probe.count == 0)
            #expect(images.image(for: record.catalogURL, pagePolicy: policy(record)) == nil)
        }
    }

    @Test func unreadableSecretsAndCorruptConfigurationDenyFallback() async throws {
        let (store, _, record, _) = try await fixture(origin: "https://cdn.test/opds")
        let secrets = ServerTestSecrets()
        secrets.fails = true
        let credentials = ServerCredentialStore(dataStore: secrets,
            markerStore: MALInMemoryInstallationMarkerStore(marker: "installed"))
        let authorizer = ServerImageAuthorization(store: store, credentials: credentials)
        let fetcher = RefererRequestFetcher()
        #expect(await cache(authorizer, fetcher: fetcher).loadImage(for: record.catalogURL, pagePolicy: policy(record)) == nil)
        #expect(await authorizer.needsSignIn.contains(record.id))
        #expect(await fetcher.requests.isEmpty)
        let corruptDirectory = directory.url.appendingPathComponent("corrupt")
        try FileManager.default.createDirectory(at: corruptDirectory, withIntermediateDirectories: true)
        try Data("broken".utf8).write(to: corruptDirectory.appendingPathComponent("servers.json"))
        let corrupt = ServerImageAuthorization(store: ServerStore(directory: corruptDirectory), credentials: credentials)
        #expect(await cache(corrupt, fetcher: fetcher).loadImage(for: record.catalogURL, pagePolicy: policy(record)) == nil)
        #expect(await fetcher.requests.isEmpty)
    }

    @Test @MainActor func compositionInjectsAuthorizationWithoutRegisteringServers() async throws {
        let (_, _, record, authorizer) = try await fixture(basic: false)
        let defaults = TestDefaults("ServerImages")
        defer { defaults.remove() }
        let registry = SourceRegistry(sources: [], defaults: defaults.defaults)
        let graph = AppComposition(defaults: defaults.defaults, directory: directory.url.appendingPathComponent("graph"),
            registry: registry, serverImageAuthorizer: authorizer)
        #expect(graph.imageCache.serverAuthorizer as? ServerImageAuthorization === authorizer)
        #expect(registry.source(id: record.sourceID) == nil)
        let productionGraph = AppComposition(defaults: defaults.defaults,
            directory: directory.url.appendingPathComponent("production"), registry: registry)
        #expect(productionGraph.imageCache.serverAuthorizer is ServerImageAuthorization)
        #expect(ImageCache.shared.serverAuthorizer is NoServerImageAuthorization)
    }

    private func oversizedBitmap() -> Data {
        let edge = 10001
        let size = ((edge + 31) / 32) * 4 * edge
        var data = Data(repeating: 0, count: 62 + size)
        func write(_ value: UInt32, _ index: Int) {
            for offset in 0..<4 { data[index + offset] = UInt8(truncatingIfNeeded: value >> (offset * 8)) }
        }
        data[0] = 0x42; data[1] = 0x4D
        write(UInt32(data.count), 2); write(62, 10); write(40, 14)
        write(UInt32(edge), 18); write(UInt32(edge), 22)
        data[26] = 1; data[28] = 1
        write(UInt32(size), 34); write(2, 46); write(2, 50)
        data[58] = 255; data[59] = 255; data[60] = 255
        return data
    }

    @Test func authorizedRedirectsPreserveOriginAndCookiesStayDisabled() throws {
        var original = URLRequest(url: URL(string: "https://server.local/SECRET/image")!)
        original.setValue("Basic secret", forHTTPHeaderField: "Authorization")
        var next = URLRequest(url: URL(string: "https://server.local:443/next")!)
        next.setValue("cookie", forHTTPHeaderField: "Cookie")
        let allowed = try #require(ImageCache.serverRedirectRequest(next, original: original))
        #expect(allowed.value(forHTTPHeaderField: "Authorization") == "Basic secret")
        #expect(allowed.value(forHTTPHeaderField: "Cookie") == nil)
        #expect(allowed.httpShouldHandleCookies == false)
        for address in ["https://evil.local/SECRET", "http://server.local/SECRET", "https://server.local:444/SECRET",
                        "https://user@server.local/SECRET", "https://server.local/{key}/image"] {
            #expect(ImageCache.serverRedirectRequest(URLRequest(url: URL(string: address)!), original: original) == nil)
        }
        let config = ImageCache.sessionConfiguration()
        #expect(config.httpCookieStorage == nil)
        #expect(config.urlCredentialStorage == nil)
        #expect(config.urlCache == nil)
        #expect(config.httpShouldSetCookies == false)
        let transport = ImageCache.makeServerSessionFetcher(for: original)
        #expect(transport.maxResponseBytes == 32 * 1024 * 1024)
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let task = session.dataTask(with: original)
        let response = HTTPURLResponse(url: original.url!, statusCode: 302, httpVersion: nil, headerFields: nil)!
        transport.urlSession(session, task: task, willPerformHTTPRedirection: response, newRequest: next) {
            #expect($0?.value(forHTTPHeaderField: "Authorization") == "Basic secret")
        }
        transport.urlSession(session, task: task, willPerformHTTPRedirection: response,
            newRequest: URLRequest(url: URL(string: "https://evil.local/SECRET")!)) { #expect($0 == nil) }
    }

    @Test func plistAllowsOnlyLocalNetworking() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("MangaCarta/Info.plist")
        let plist = try #require(PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil) as? [String: Any])
        let ats = try #require(plist["NSAppTransportSecurity"] as? [String: Bool])
        #expect(ats == ["NSAllowsLocalNetworking": true])
        #expect(plist["NSLocalNetworkUsageDescription"] as? String
            == "MangaCarta connects to comic servers you add, such as Komga or Kavita, on your home network.")
        #expect(plist["NSBonjourServices"] == nil)
    }
}

private struct ServerImageResponseFetcher: URLSessionDataFetching {
    let bytes: Data
    var finalURL: URL?
    var resource: URLSessionResourceFetchType = .networkLoad
    var status = 200
    func fetch(_ request: URLRequest) async throws -> URLSessionFetchResult {
        URLSessionFetchResult(data: bytes,
            response: HTTPURLResponse(url: finalURL ?? request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!,
            connectedPeerAddress: "192.168.1.20", resourceFetchType: resource)
    }
}

private final class ServerImageReportProbe: ImageLoadReporting, @unchecked Sendable {
    private let lock = NSLock()
    private var total = 0
    var count: Int { lock.withLock { total } }
    func report(_ report: ImageLoadReport, to target: ImageLoadReportTarget) { lock.withLock { total += 1 } }
}

private final class ServerImageDecodeProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var total = 0
    var count: Int { lock.withLock { total } }
    func decode(_ data: Data) -> UIImage? {
        lock.withLock { total += 1 }
        return UIImage(data: data)
    }
}

private struct ServerImageResolver: HostNameResolving {
    func addresses(for host: String) async throws -> [String] {
        [host.first?.isNumber == true ? host : "93.184.216.34"]
    }
}

private actor ServerImageRecordsProbe {
    let store: ServerStore
    private(set) var count = 0
    init(store: ServerStore) { self.store = store }
    func records() async throws -> [ServerRecord] {
        count += 1
        return try await store.records()
    }
}
