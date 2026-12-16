import Foundation

protocol ServerRequestAuthorizing: Sendable {
    func authorizedRequest(for url: URL) async -> URLRequest?
    /// A recognized server with missing credentials must never fall through to public loading.
    func permitsPublicFallback(for url: URL) async -> Bool
    func signInRequired(for url: URL) async
}

struct NoServerImageAuthorization: ServerRequestAuthorizing {
    func authorizedRequest(for url: URL) async -> URLRequest? { nil }
    func permitsPublicFallback(for url: URL) async -> Bool { true }
    func signInRequired(for url: URL) async {}
}

/// Stores and credentials remain separate: only a request ever contains the secret.
/// Settings can consume the sign-in state in slice 4; constructing this object registers no Source.
actor ServerImageAuthorization: ServerRequestAuthorizing {
    let store: ServerStore
    let credentials: ServerCredentialStore
    private(set) var needsSignIn: Set<UUID> = []

    init(store: ServerStore, credentials: ServerCredentialStore) {
        self.store = store
        self.credentials = credentials
    }

    func authorizedRequest(for url: URL) async -> URLRequest? {
        guard let record = try? await store.records().first(where: {
            ServerRequestPolicy.sameOrigin(url, $0.catalogURL)
        }) else { return nil }
        do {
            let credential = try await credentials.load(serverID: record.id)
            return try ServerRequestPolicy.authorizedRequest(for: url, record: record, credential: credential)
        } catch {
            if error is ServerCredentialError || (error as? ServerError) == .unauthorized {
                needsSignIn.insert(record.id)
            }
            return nil
        }
    }

    func permitsPublicFallback(for url: URL) async -> Bool {
        guard let records = try? await store.records() else { return false }
        return !records.contains { ServerRequestPolicy.sameOrigin(url, $0.catalogURL) }
    }

    func signInRequired(for url: URL) async {
        guard let records = try? await store.records() else { return }
        for record in records where ServerRequestPolicy.sameOrigin(url, record.catalogURL) {
            needsSignIn.insert(record.id)
        }
    }
}
