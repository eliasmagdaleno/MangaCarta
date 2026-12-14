import Foundation
import Testing
@testable import MangaCarta

@MainActor @Suite struct ServerSourceRegistrarTests {
    @Test func restoreEditRemovePreserveIdentity() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let defaults = TestDefaults("server-registrar")
        defer { defaults.remove() }
        let store = ServerStore(directory: directory)
        let data = ServerTestSecrets()
        let credentials = ServerCredentialStore(dataStore: data, markerStore: MALInMemoryInstallationMarkerStore(marker: "installed"))
        let registry = SourceRegistry(sources: [LocalSource()], defaults: defaults.defaults)
        var record = ServerRecord(name: "Home", catalogURL: URL(string: "https://home.local/opds")!)
        try await store.upsert(record)
        try await credentials.save(ServerCredential(password: "secret", pathKey: "key"), serverID: record.id)
        let registrar = ServerSourceRegistrar(store: store, credentials: credentials, registry: registry) { record in
            ServerSource(record: record, catalog: ServerCatalog(search: nil, searchBaseURL: nil, newTitlesURL: nil),
                transport: ServerFixtureTransport([:]), redactedHref: { $0 }, contentPolicy: .opdsEvidenceOnly)
        }
        try await registrar.sync()
        #expect(registry.sources.map(\.id) == ["local", record.sourceID])
        record.catalogURL = URL(string: "https://moved.local/opds")!
        try await store.upsert(record)
        try await registrar.sync()
        #expect((registry.source(id: record.sourceID) as? ServerSource)?.record.catalogURL.host == "moved.local")
        data.fails = true
        await #expect(throws: ServerCredentialError.self) { try await registrar.remove(id: record.id) }
        #expect(try await store.records().count == 1)
        data.fails = false
        try await registrar.remove(id: record.id)
        #expect(registry.source(id: record.sourceID) == nil)
        #expect(try await credentials.load(serverID: record.id) == nil)
        #expect(try await ServerStore(directory: directory).knownServerIDs() == [record.id])
        let relaunched = SourceRegistry(sources: [LocalSource()], defaults: defaults.defaults)
        let restored = ServerSourceRegistrar(store: ServerStore(directory: directory), credentials: credentials,
            registry: relaunched) { _ in throw ServerError.unreachable }
        try await restored.sync()
        relaunched.setInstalledSources([])
        relaunched.setKnownSourceIDs([])
        let removed = ServerTestFeed.manga(ServerTestFeed.source(transport: ServerFixtureTransport([:])))
        let listing = Manga(id: removed.id, sourceId: record.sourceID, title: "Saved", description: "",
                            status: "unknown", year: nil, coverURL: nil, malId: nil)
        #expect(relaunched.source(for: listing) == nil)
        #expect(!relaunched.permitsExternalMatching(sourceID: record.sourceID))
    }

    @Test func failedDiscoveryRetainsUnavailableRecord() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let suite = TestDefaults("failed-server-discovery"); defer { suite.remove() }
        let store = ServerStore(directory: directory)
        let record = ServerRecord(name: "Unreachable", catalogURL: URL(string: "https://offline.local/opds")!)
        try await store.upsert(record)
        let credentials = ServerCredentialStore(dataStore: ServerTestSecrets(),
            markerStore: MALInMemoryInstallationMarkerStore(marker: "installed"))
        let registry = SourceRegistry(sources: [LocalSource()], defaults: suite.defaults)
        let registrar = ServerSourceRegistrar(store: store, credentials: credentials, registry: registry) { _ in
            throw ServerError.unreachable
        }
        await #expect(throws: ServerError.unreachable) { try await registrar.sync() }
        #expect(try await store.records() == [record])
        #expect(registry.source(id: record.sourceID) == nil)
        #expect(!registry.permitsExternalMatching(sourceID: record.sourceID))
    }
}
