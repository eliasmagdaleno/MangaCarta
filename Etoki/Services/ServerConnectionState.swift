import Foundation

@MainActor final class ServerConnectionState: ObservableObject {
    enum State: String { case reachable = "Reachable", unreachable = "Can't reach", needsSignIn = "Sign in again" }
    @Published private var states: [UUID: State] = [:]
    private var answered: Set<UUID> = []
    /// Empty until the app has heard from the server since launch: no status is not "Can't reach".
    func value(for id: UUID) -> String { states[id]?.rawValue ?? "" }
    /// A server saved without a successful check ("Save anyway") has no catalog snapshot,
    /// so it reads "Can't reach" until a request succeeds, including after a relaunch.
    func value(for record: ServerRecord) -> String {
        states[record.id]?.rawValue ?? (record.catalog == nil ? State.unreachable.rawValue : "")
    }
    func hasAnswered(_ id: UUID) -> Bool { answered.contains(id) }
    func update(_ id: UUID, state: State) {
        states[id] = state
        if state == .reachable { answered.insert(id) }
    }
}

/// Observes actual requests; the registrar itself never initiates a request.
struct ServerObservedTransport: ServerTransport {
    let transport: any ServerTransport
    let id: UUID
    let state: ServerConnectionState
    func get(_ url: URL) async throws -> Data {
        do {
            let bytes = try await transport.get(url)
            await state.update(id, state: .reachable)
            return bytes
        } catch {
            if !(error is CancellationError) {
                await state.update(id, state: (error as? ServerError) == .unauthorized ? .needsSignIn : .unreachable)
            }
            throw error
        }
    }
}

/// Unsaved credentials exist in memory only, using the same request policy and loader as saved feeds.
struct ServerDraftTransport: ServerTransport {
    let record: ServerRecord
    let credential: ServerCredential
    func get(_ url: URL) async throws -> Data {
        do {
            let request = try ServerRequestPolicy.authorizedRequest(for: url, record: record, credential: credential)
            let configuration = URLSessionConfiguration.ephemeral
            configuration.httpCookieStorage = nil
            configuration.httpShouldSetCookies = false
            configuration.urlCredentialStorage = nil
            configuration.timeoutIntervalForRequest = 30
            configuration.timeoutIntervalForResource = 30
            return try await ServerDataLoad(record: record, credential: credential).load(request, configuration: configuration)
        } catch let error as URLError {
            switch error.code {
            case .cancelled: throw CancellationError()
            case .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateHasUnknownRoot,
                 .serverCertificateNotYetValid, .secureConnectionFailed: throw ServerError.certificateUntrusted
            default: throw ServerError.unreachable
            }
        }
    }
}
