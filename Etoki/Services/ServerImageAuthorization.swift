import Foundation

enum ServerImageAuthorizationDecision: Sendable {
    case authorized(URLRequest)
    case publicImage
    case refused
}

protocol ServerRequestAuthorizing: Sendable {
    func authorization(for url: URL, sourceID: QualifiedSourceID?) async -> ServerImageAuthorizationDecision
    func signInRequired(for sourceID: QualifiedSourceID?) async
}

struct NoServerImageAuthorization: ServerRequestAuthorizing {
    func authorization(for url: URL, sourceID: QualifiedSourceID?) async -> ServerImageAuthorizationDecision {
        sourceID?.rawValue.hasPrefix("server:") == true ? .refused : .publicImage
    }
    func signInRequired(for sourceID: QualifiedSourceID?) async {}
}

/// One records read per network load, with ServerStore remaining the configuration authority.
/// A Source's identity and exact origin must both match before the host opens its credentials.
actor ServerImageAuthorization: ServerRequestAuthorizing {
    private let readRecords: @Sendable () async throws -> [ServerRecord]
    private let credentials: ServerCredentialStore
    private let stateChanged: @Sendable (UUID) async -> Void
    private(set) var needsSignIn: Set<UUID> = []

    init(store: ServerStore, credentials: ServerCredentialStore,
         stateChanged: @escaping @Sendable (UUID) async -> Void = { _ in }) {
        self.readRecords = { try await store.records() }
        self.credentials = credentials
        self.stateChanged = stateChanged
    }

    init(readRecords: @escaping @Sendable () async throws -> [ServerRecord], credentials: ServerCredentialStore) {
        self.readRecords = readRecords
        self.credentials = credentials
        self.stateChanged = { _ in }
    }

    func authorization(for url: URL, sourceID: QualifiedSourceID?) async -> ServerImageAuthorizationDecision {
        let serverSource = sourceID?.rawValue.hasPrefix("server:") == true
        let records: [ServerRecord]
        do { records = try await readRecords() }
        catch { return serverSource ? .refused : .publicImage }
        guard let record = records.first(where: { $0.sourceID == sourceID?.rawValue }) else {
            if serverSource || records.contains(where: { ServerRequestPolicy.sameOrigin(url, $0.catalogURL) }) {
                return .refused
            }
            return .publicImage
        }
        do {
            try ServerRequestPolicy.validate(url, record: record)
            let credential = try await credentials.load(serverID: record.id)
            return .authorized(try ServerRequestPolicy.authorizedRequest(for: url, record: record, credential: credential))
        } catch {
            if error is ServerCredentialError || (error as? ServerError) == .unauthorized {
                needsSignIn.insert(record.id)
                await stateChanged(record.id)
            }
            return .refused
        }
    }

    func signInRequired(for sourceID: QualifiedSourceID?) async {
        guard let raw = sourceID?.rawValue, raw.hasPrefix("server:"),
              let id = UUID(uuidString: String(raw.dropFirst("server:".count))) else { return }
        needsSignIn.insert(id)
        await stateChanged(id)
    }
}
