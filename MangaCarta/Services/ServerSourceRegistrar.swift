import Foundation

/// Explicitly invoked by tests in slice 2. Production composition constructs no registrar.
@MainActor final class ServerSourceRegistrar {
    private let store: ServerStore
    private let credentials: ServerCredentialStore
    private let registry: SourceRegistry
    private let makeSource: (ServerRecord) async throws -> ServerSource

    init(store: ServerStore, credentials: ServerCredentialStore, registry: SourceRegistry,
         makeSource: @escaping (ServerRecord) async throws -> ServerSource) {
        self.store = store
        self.credentials = credentials
        self.registry = registry
        self.makeSource = makeSource
    }

    func sync() async throws {
        let records = try await store.records()
        let known = try await store.knownServerIDs()
        registry.setKnownServerSourceIDs(Set(known.map { "server:\($0.uuidString.lowercased())" }))
        var sources: [MangaSource] = []
        var firstFailure: Error?
        for record in records {
            do { sources.append(try await makeSource(record)) }
            catch { if firstFailure == nil { firstFailure = error } }
        }
        registry.setServerSources(sources)
        if let firstFailure { throw firstFailure }
    }

    func remove(id: UUID) async throws {
        try await credentials.delete(serverID: id)
        try await store.remove(id: id)
        try await sync()
    }
}
