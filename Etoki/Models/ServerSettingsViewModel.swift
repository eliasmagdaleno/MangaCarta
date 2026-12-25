import Foundation

enum ServerSettingsCopy {
    static let cleartextWarning = "This server uses http://, so your password is sent unencrypted on your network."
    static let localNetworkHint = "Etoki couldn't reach this address. If you declined local network access, turn it on in Settings → Privacy & Security → Local Network."
    static let addTitle = "Add server"
    static let editTitle = "Edit server"
    static func found(_ title: String, count: Int) -> String {
        "Found \(title) · \(count) \(count == 1 ? "library" : "libraries")"
    }
    static func removal(_ name: String) -> String {
        "Its titles leave Browse and can't be read until you add the server again. Library entries and reading history are kept."
    }
    static func message(_ error: Error, name: String) -> String {
        if error is OPDSFeedError { return "This address answered, but it isn't an OPDS catalog." }
        switch error as? ServerError {
        case .unreachable: return "Can't reach \(name). Check you're on the same network and the server is running."
        case .unauthorized: return "\(name) didn't accept the username or password."
        case .certificateUntrusted: return "This server's certificate isn't trusted by iOS."
        case .cleartextRefused: return "Use https:// for servers outside your home network."
        case .noStreamableBooks: return "This server doesn't stream these books page by page."
        default: return "This server could not be saved."
        }
    }
}

@MainActor final class ServerSettingsViewModel: ObservableObject {
    typealias TransportFactory = @Sendable (ServerRecord, ServerCredential) -> any ServerTransport
    @Published private(set) var records: [ServerRecord] = []
    @Published var address = "" { didSet { guardStoredPassword() } }
    @Published var name = ""
    @Published var authMode: ServerAuthMode = .basic
    @Published var username = ""
    @Published var password = ""
    @Published private(set) var errorMessage: String?
    @Published private(set) var resultMessage: String?
    @Published private(set) var isBusy = false
    @Published private(set) var showsLocalNetworkHint = false
    @Published private(set) var draftID = UUID()
    let connectionState: ServerConnectionState
    private let store: ServerStore
    private let credentials: ServerCredentialStore
    private let registrar: ServerSourceRegistrar
    private let makeTransport: TransportFactory
    private var original: ServerRecord?
    private var existingKey: String?
    /// The saved password prefilled by `beginEdit`, and whether it is hidden because the address
    /// now names another origin. Stored secrets belong to the saved origin only.
    private var storedPassword: String?
    private var hidesStoredPassword = false
    private var session = UUID()
    private var failedDraft: Draft?

    private struct Draft: Equatable {
        let address: String
        let name: String
        let auth: ServerAuthMode
        let username: String
        let password: String
    }
    private var draft: Draft { Draft(address: address, name: name, auth: authMode, username: username, password: password) }
    var canSaveAnyway: Bool { failedDraft == draft && failedDraft != nil && !isBusy }
    var isEditing: Bool { original != nil }
    var resolvedAddress: String {
        guard let normalized = try? ServerAddress.normalized(address) else { return "" }
        return ServerAddress.separatingKey(normalized).url.absoluteString
    }
    var showsCleartextWarning: Bool { authMode == .basic && (try? ServerAddress.normalized(address).scheme) == "http" }

    init(store: ServerStore, credentials: ServerCredentialStore, registry: SourceRegistry,
         connectionState: ServerConnectionState? = nil,
         makeTransport: @escaping TransportFactory = { ServerDraftTransport(record: $0, credential: $1) },
         savedTransport: (@Sendable (ServerRecord) -> any ServerTransport)? = nil,
         registrar: ServerSourceRegistrar? = nil) {
        self.store = store
        self.credentials = credentials
        self.makeTransport = makeTransport
        let state = connectionState ?? ServerConnectionState()
        self.connectionState = state
        self.registrar = registrar ?? ServerSourceRegistrar(store: store, credentials: credentials, registry: registry) { record in
            let transport = savedTransport?(record) ?? URLSessionServerTransport(record: record, credentials: credentials)
            return ServerSource(record: record, catalog: record.catalog ?? .empty,
                transport: ServerObservedTransport(transport: transport, id: record.id, state: state), redactedHref: { href in
                    let credential = try await credentials.load(serverID: record.id)
                    return try ServerRequestPolicy.redactedHref(href, record: record, pathKey: credential?.pathKey)
                }, contentPolicy: .opdsEvidenceOnly)
        }
    }

    func load() async {
        do {
            records = try await store.records()
            try await registrar.sync()
        } catch { errorMessage = ServerSettingsCopy.message(error, name: name) }
    }

    func beginAdd() {
        cancel()
        original = nil; draftID = UUID(); address = ""; name = ""; username = ""; authMode = .basic
    }

    func beginEdit(_ record: ServerRecord) async {
        cancel()
        original = record; draftID = record.id
        address = record.catalogURL.absoluteString; name = record.name
        username = record.username ?? ""; authMode = record.authMode
        let token = session
        do {
            let credential = try await credentials.load(serverID: record.id)
            guard token == session else { return }
            password = credential?.password ?? ""; existingKey = credential?.pathKey
            storedPassword = credential?.password; hidesStoredPassword = false
            guardStoredPassword()
        } catch { errorMessage = ServerSettingsCopy.message(error, name: record.name) }
    }

    func cancel() {
        session = UUID(); password = ""; existingKey = nil; storedPassword = nil; hidesStoredPassword = false
        errorMessage = nil; resultMessage = nil; failedDraft = nil; showsLocalNetworkHint = false
    }

    func testAndSave() async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        errorMessage = nil; resultMessage = nil; failedDraft = nil; showsLocalNetworkHint = false
        let snapshot = draft
        let token = session
        do {
            let typed = try ServerAddress.normalized(address)
            let separated = ServerAddress.separatingKey(typed)
            let credential = ServerCredential(password: authMode == .basic ? password : nil,
                                              pathKey: separated.key ?? storedKey(for: separated.url))
            var lastError: Error = ServerError.unreachable
            for candidate in ServerAddress.candidates(separated.url) {
                try Task.checkCancellation()
                var record = try await makeRecord(url: candidate)
                let transport = makeTransport(record, credential)
                do {
                    let bytes = try await transport.get(candidate)
                    let feed = try OPDSFeedParser.parse(bytes)
                    let catalog = try await ServerCatalog.discover(record: record, transport: RootTransport(
                        root: candidate, bytes: bytes, transport: transport))
                    guard session == token, draft == snapshot, !Task.isCancelled else { return false }
                    if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { name = feed.title }
                    record.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    record.catalog = try catalog.redacted(record: record, pathKey: credential.pathKey)
                    resultMessage = ServerSettingsCopy.found(feed.title, count: feed.entries.count)
                    connectionState.update(record.id, state: .reachable)
                    return await persist(record, credential: credential)
                } catch is CancellationError { return false }
                catch {
                    if Self.priority(error) >= Self.priority(lastError) { lastError = error }
                }
            }
            guard token == session, draft == snapshot else { return false }
            failedDraft = snapshot
            show(lastError, url: typed)
        } catch is CancellationError { return false }
        catch { if token == session { show(error, url: nil) } }
        return false
    }

    func saveAnyway() async -> Bool {
        guard canSaveAnyway, let typed = try? ServerAddress.normalized(address) else { return false }
        isBusy = true
        defer { isBusy = false }
        let separated = ServerAddress.separatingKey(typed)
        let record: ServerRecord
        do { record = try await makeRecord(url: separated.url) }
        catch { errorMessage = ServerSettingsCopy.message(error, name: name); return false }
        return await persist(record, credential: ServerCredential(password: authMode == .basic ? password : nil,
                                                                   pathKey: separated.key ?? storedKey(for: separated.url)))
    }

    func remove(_ record: ServerRecord) async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        do {
            try await registrar.remove(id: record.id)
            records = try await store.records()
            return true
        } catch { errorMessage = ServerSettingsCopy.message(error, name: record.name); return false }
    }

    private func isSavedOrigin(_ url: URL?) -> Bool {
        guard let original else { return true }
        guard let url else { return false }
        return ServerRequestPolicy.sameOrigin(url, original.catalogURL)
    }

    private func storedKey(for url: URL) -> String? { isSavedOrigin(url) ? existingKey : nil }

    /// Clears an untouched prefilled password while the address names another origin, and puts it
    /// back if the address returns. A password the reader typed is never touched.
    private func guardStoredPassword() {
        guard let storedPassword else { return }
        if isSavedOrigin(try? ServerAddress.normalized(address)) {
            if hidesStoredPassword && password.isEmpty { password = storedPassword }
            hidesStoredPassword = false
        } else if !hidesStoredPassword && password == storedPassword {
            password = ""; hidesStoredPassword = true
        }
    }

    private func makeRecord(url: URL) async throws -> ServerRecord {
        var record = original ?? ServerRecord(id: draftID, name: name, catalogURL: url)
        // Adding a removed server again reconnects its titles, as removing it promised.
        if original == nil, let id = try await store.reusableID(for: url) { record.id = id }
        record.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if record.name.isEmpty { record.name = url.host ?? "" }
        record.catalogURL = url; record.authMode = authMode
        record.username = authMode == .basic ? username : nil
        record.allowsCleartext = url.scheme?.lowercased() == "http"
        // An edited address cannot retain stale discovery URLs from another origin.
        record.catalog = nil
        return record
    }

    private func persist(_ record: ServerRecord, credential: ServerCredential) async -> Bool {
        // Once saving starts, sheet dismissal must not interrupt the store/Keychain/registry commit.
        await Task { await commit(record, credential: credential) }.value
    }

    private func commit(_ record: ServerRecord, credential: ServerCredential) async -> Bool {
        do {
            let previous = try await credentials.load(serverID: record.id)
            // Read before changing Keychain so corrupt configuration cannot consume secrets.
            _ = try await store.records()
            try await credentials.save(credential, serverID: record.id)
            do { try await store.upsert(record) }
            catch {
                if let previous { try await credentials.save(previous, serverID: record.id) }
                else { try await credentials.delete(serverID: record.id) }
                throw error
            }
            records = try await store.records()
            do { try await registrar.sync() }
            catch {
                errorMessage = "Server saved. Couldn't load its titles."
                return false
            }
            password = ""; existingKey = nil; storedPassword = nil; hidesStoredPassword = false; failedDraft = nil
            return true
        } catch { errorMessage = ServerSettingsCopy.message(error, name: record.name); return false }
    }

    private func show(_ error: Error, url: URL?) {
        errorMessage = ServerSettingsCopy.message(error, name: name.isEmpty ? (url?.host ?? "") : name)
        let unauthorized = (error as? ServerError) == .unauthorized
        if original == nil { connectionState.update(draftID, state: unauthorized ? .needsSignIn : .unreachable) }
        showsLocalNetworkHint = (error as? ServerError) == .unreachable
            && url.map { ServerRequestPolicy.isLAN($0.host ?? "") } == true
            && !connectionState.hasAnswered(draftID) && original?.catalog == nil
    }

    private static func priority(_ error: Error) -> Int {
        switch error as? ServerError {
        case .unauthorized, .certificateUntrusted: return 3
        case .unreachable: return 0
        default: return error is OPDSFeedError ? 2 : 1
        }
    }

    private struct RootTransport: ServerTransport {
        let root: URL
        let bytes: Data
        let transport: any ServerTransport
        func get(_ url: URL) async throws -> Data { url == root ? bytes : try await transport.get(url) }
    }
}
