import XCTest
@testable import Etoki

/// Publication order is simulated at the HTTP byte boundary, through the production
/// transport/verifier, installer, registrar and automatic update coordinator.
@MainActor
final class RepositoryPublicationWindowTests: XCTestCase {
    func testNewScriptWithOldIndexFailsClosedThenRecovers() async throws {
        try await exercise(.newScript)
    }

    func testNewIndexWithOldScriptFailsClosedThenRecovers() async throws {
        try await exercise(.oldScript)
    }

    func testNewIndexWithOldSignatureFailsClosedThenRecovers() async throws {
        try await exercise(.oldSignature)
    }

    func testVersionedPathsUpdateDuringTheWindow() async throws {
        try await exercise(.versioned)
    }

    private enum Window { case newScript, oldScript, oldSignature, versioned }

    private func exercise(_ window: Window) async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = RepositoryStore(directory: directory)
        let lifecycle = SourceLifecycleRegistry()
        let fetcher = PublicationFetcher()
        let transport = URLSessionRepositoryTransport(resolver: PublicRepositoryResolver(), fetcher: fetcher,
                                                      supportedFormats: [1, 2])
        var clock = Date(timeIntervalSince1970: 100_000)
        let installer = ExtensionInstaller(store: store, registry: lifecycle, transport: transport,
            dataEraser: TrustHarness.Eraser(), acknowledgeAdult: { _ in true }, confirmTrust: { _ in true })
        let defaults = TestDefaults("publication-window")
        defer { defaults.remove() }
        let registry = SourceRegistry(sources: [], defaults: defaults.defaults)
        let registrar = ExtensionSourceRegistrar(store: store, lifecycle: lifecycle,
            host: FixtureSourceHost(site: PortFixtures.weebCentralSite), registry: registry)
        defer { _ = registrar }
        let coordinator = RepositoryUpdateCoordinator(installer: installer, isEnabled: { true }, now: { clock })
        let initial = try document(1)
        try fetcher.offer(index: initial, signatureFor: initial, scripts: ["engine.js": script(1)])
        let repository = try await installer.addRepository(at: RepositorySigningFixture.indexURL)
        _ = try await installer.install(localId: "example", from: repository.id)
        let sourceID = ExtensionInstaller.qualifiedID(repositoryID: repository.id, localId: "example")
        let oldSource = try XCTUnwrap(registry.source(id: sourceID.rawValue) as? ExtensionSource)
        let oldListing = installer.listings[repository.id]
        let next = try document(2, path: window == .versioned ? "bundles/2/engine.js" : "engine.js")
        switch window {
        case .newScript:
            // Version 2's index is cached while the mutable script has already moved to 3.
            try fetcher.offer(index: next, signatureFor: next, scripts: ["engine.js": script(3)])
        case .oldScript:
            try fetcher.offer(index: next, signatureFor: next, scripts: ["engine.js": script(1)])
        case .oldSignature:
            try fetcher.offer(index: next, signatureFor: initial, scripts: ["engine.js": script(2)])
        case .versioned:
            try fetcher.offer(index: next, signatureFor: next,
                              scripts: ["engine.js": script(3), "bundles/2/engine.js": script(2)])
        }
        await coordinator.run(deadline: nil)
        if window != .versioned {
            XCTAssertEqual(store.bundle("example-engine", in: repository.id)?.version, 1)
            XCTAssertEqual(store.scriptData(for: "example-engine", in: repository.id), script(1))
            XCTAssertTrue(registry.source(id: sourceID.rawValue) as? ExtensionSource === oldSource)
            let results = try await oldSource.search(title: "anything", limit: 10, offset: 0)
            XCTAssertEqual(results.map(\.title), ["Version 1"])
            if window == .oldSignature {
                XCTAssertEqual(installer.listings[repository.id], oldListing)
                XCTAssertNotNil(store.repository(repository.id)?.lastAutomaticError)
            } else {
                XCTAssertEqual(store.snapshot.updateStatuses?.first?.kind, "failed")
            }
            clock.addTimeInterval(UpdateTuning.repositoryCheckInterval)
            try fetcher.offer(index: next, signatureFor: next, scripts: ["engine.js": script(2)])
            await coordinator.run(deadline: nil)
        }
        XCTAssertEqual(store.bundle("example-engine", in: repository.id)?.version, 2)
        XCTAssertEqual(store.scriptData(for: "example-engine", in: repository.id), script(2))
        let current = try XCTUnwrap(registry.source(id: sourceID.rawValue))
        let results = try await current.search(title: "anything", limit: 10, offset: 0)
        XCTAssertEqual(results.map(\.title), ["Version 2"])
        if window == .versioned {
            XCTAssertTrue(fetcher.requests.contains(URL(string: "https://repo.example/bundles/2/engine.js")!))
        }
    }

    private func document(_ version: Int, path: String = "engine.js") throws -> Data {
        var root = RepositorySigningFixture.format2Root()
        root["sequence"] = version
        root["bundles"] = [["id": "example-engine", "version": version, "script": path,
                           "scriptSHA256": SourceUpdateHarness.digest(script(version)),
                           "sources": [SourceUpdateHarness.source()]]]
        return try RepositorySigningFixture.data(root)
    }

    private func script(_ version: Int) -> Data {
        Data("""
        registerEngine("madara", { invoke: function () {
          return { ok: true, value: { items: [{ id: "title", title: "Version \(version)" }],
                                     nextCursor: null, exhausted: true } };
        } });
        """.utf8)
    }
}

private final class PublicationFetcher: URLSessionDataFetching, @unchecked Sendable {
    private var current = ScriptedRepositoryFetcher([:])
    var requests: [URL] { current.requests }

    func offer(index: Data, signatureFor: Data, scripts: [String: Data]) throws {
        var answers: [URL: ScriptedRepositoryFetcher.Answer] = [
            RepositorySigningFixture.indexURL: .init(body: index),
            RepositorySigningFixture.signatureURL: .init(body: try RepositorySigningFixture.sign(signatureFor))
        ]
        for (path, bytes) in scripts {
            answers[URL(string: path, relativeTo: RepositorySigningFixture.indexURL)!.absoluteURL] = .init(body: bytes)
        }
        current = ScriptedRepositoryFetcher(answers)
    }

    func fetch(_ request: URLRequest) async throws -> URLSessionFetchResult {
        try await current.fetch(request)
    }
}
