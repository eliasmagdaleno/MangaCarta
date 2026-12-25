import Foundation
import Testing
@testable import Etoki

@MainActor @Suite struct ServerSettingsViewModelTests {
    private let root = Data("""
    <feed xmlns="http://www.w3.org/2005/Atom"><title>Home Komga</title>
    <link rel="http://opds-spec.org/sort/new" href="/latest"/>
    <entry><title>Library</title><link rel="subsection" href="/libraries/1"/></entry></feed>
    """.utf8)

    @Test(arguments: [ServerError.unreachable, .unauthorized])
    func failedEditDoesNotChangeSavedStatus(failure: ServerError) async throws {
        let harness = Harness(); defer { harness.clean() }
        let model = harness.model(Probe(replies: ["": root]))
        model.beginAdd(); model.address = "https://nas.local"; model.authMode = .none
        #expect(await model.testAndSave())
        let saved = try #require(model.records.first)
        let editing = ServerSettingsViewModel(store: harness.store, credentials: harness.credentials,
            registry: harness.registry, connectionState: model.connectionState,
            makeTransport: { _, _ in Probe(replies: [:], failure: failure) })
        await editing.beginEdit(saved)
        editing.address = "https://other.local"
        #expect(!(await editing.testAndSave()))
        editing.cancel()
        #expect(model.connectionState.value(for: saved.id) == "Reachable")
        #expect(try await harness.store.records().first == saved)
    }

    @Test func successfulProbeKeepsTrimmedName() async throws {
        let harness = Harness(); defer { harness.clean() }
        let model = harness.model(Probe(replies: ["": root]))
        model.beginAdd(); model.address = "https://nas.local"; model.authMode = .none
        model.name = "  Home \n"
        #expect(await model.testAndSave())
        #expect(try await harness.store.records().first?.name == "Home")
        #expect(model.records.first?.name == "Home")
    }

    @Test func registrationFailureReportsSavedRecord() async throws {
        let harness = Harness(); defer { harness.clean() }
        let registrar = ServerSourceRegistrar(store: harness.store, credentials: harness.credentials,
            registry: harness.registry, makeSource: { _ in throw ServerError.unreachable })
        let root = self.root
        let model = ServerSettingsViewModel(store: harness.store, credentials: harness.credentials,
            registry: harness.registry, makeTransport: { _, _ in Probe(replies: ["": root]) },
            registrar: registrar)
        model.beginAdd(); model.address = "https://nas.local"; model.authMode = .none
        #expect(!(await model.testAndSave()))
        #expect(try await harness.store.records().count == 1)
        #expect(model.records.count == 1)
        #expect(model.errorMessage == "Server saved. Couldn't load its titles.")
    }

    @Test func removalOnlyAsksInTitle() {
        #expect(ServerSettingsCopy.removal("Home") == "Its titles leave Browse and can't be read until you add the server again. "
            + "Library entries and reading history are kept.")
    }

    @Test func normalizesAddressesAndProbeCandidates() throws {
        #expect(try ServerAddress.normalized("  nas:25600  ").absoluteString == "http://nas:25600")
        #expect(try ServerAddress.normalized("192.168.1.2:8080").scheme == "http")
        #expect(try ServerAddress.normalized("example.org").scheme == "https")
        #expect(try ServerAddress.normalized("https://nas:25600").scheme == "https")
        let url = try ServerAddress.normalized("https://nas.local/proxy/")
        #expect(ServerAddress.candidates(url).map(\.path) == ["/proxy", "/proxy/opds/v1.2/catalog", "/proxy/api/opds"])
        for text in ["", "https://u:secret@nas.local", "file:///tmp/feed", "https://nas.local/\\evil"] {
            #expect(throws: (any Error).self) { try ServerAddress.normalized(text) }
        }
    }

    @Test func refusesCleartextToPublicHost() throws {
        for text in ["http://example.org", "http://100.64.0.1", "http://8.8.8.8"] {
            #expect(throws: ServerError.cleartextRefused) { try ServerAddress.normalized(text) }
        }
        #expect(ServerSettingsCopy.message(ServerError.cleartextRefused, name: "Home")
            == "Use https:// for servers outside your home network.")
    }

    @Test func probeOrderAndErrorMessages() async throws {
        let harness = Harness()
        defer { harness.clean() }
        let transport = Probe(replies: ["/opds/v1.2/catalog": root])
        let model = harness.model(transport)
        model.beginAdd()
        model.address = "https://nas.local"
        model.authMode = .none
        #expect(await model.testAndSave())
        #expect(await transport.paths == ["", "/opds/v1.2/catalog"])
        let record = try #require(try await harness.store.records().first)
        #expect(record.name == "Home Komga")
        #expect(record.catalogURL.path == "/opds/v1.2/catalog")
        #expect(model.resolvedAddress == "https://nas.local")
        #expect(model.connectionState.value(for: record.id) == "Reachable")
        #expect(harness.registry.source(id: record.sourceID)?.name == "Home Komga")
        #expect(harness.registry.source(id: record.sourceID)?.homeFeedCapabilities == [.newTitles])
        let messages: [(Error, String)] = [
            (ServerError.unauthorized, "Home didn't accept the username or password."),
            (ServerError.unreachable, "Can't reach Home. Check you're on the same network and the server is running."),
            (OPDSFeedError.notOPDS, "This address answered, but it isn't an OPDS catalog."),
            (ServerError.certificateUntrusted, "This server's certificate isn't trusted by iOS."),
            (ServerError.noStreamableBooks, "This server doesn't stream these books page by page.")
        ]
        for (error, message) in messages { #expect(ServerSettingsCopy.message(error, name: "Home") == message) }
    }

    @Test func failedProbeRequiresExplicitUnchangedSaveAnyway() async throws {
        let harness = Harness(); defer { harness.clean() }
        let transport = Probe(replies: [:])
        let model = harness.model(transport)
        model.beginAdd(); model.address = "nas.local:8080"; model.password = "PASSWORD_SENTINEL"
        #expect(!(await model.saveAnyway()))
        #expect(!(await model.testAndSave()))
        #expect(await transport.paths == ["", "/opds/v1.2/catalog", "/api/opds"])
        #expect(model.canSaveAnyway)
        #expect(model.showsLocalNetworkHint)
        #expect(try await harness.store.records().isEmpty)
        #expect(try await harness.credentials.load(serverID: model.draftID) == nil)
        model.address = "other.local"
        #expect(!model.canSaveAnyway)
        #expect(!(await model.saveAnyway()))
        model.address = "nas.local:8080"
        #expect(await model.saveAnyway())
        let saved = try #require(try await harness.store.records().first)
        #expect(harness.registry.source(id: saved.sourceID) != nil)
        #expect(model.connectionState.value(for: saved.id) == "Can't reach")
        #expect(try await harness.credentials.load(serverID: saved.id)?.password == "PASSWORD_SENTINEL")
        model.cancel()
        #expect(model.password.isEmpty)
    }

    @Test func unauthorizedNeverGetsLocalNetworkHint() async throws {
        let harness = Harness(); defer { harness.clean() }
        let model = harness.model(Probe(replies: [:], failure: .unauthorized))
        model.beginAdd(); model.address = "nas.local"; model.name = "Home"
        #expect(!(await model.testAndSave()))
        #expect(!model.showsLocalNetworkHint)
        #expect(model.errorMessage == "Home didn't accept the username or password.")
        #expect(model.connectionState.value(for: model.draftID) == "Sign in again")
    }

    @Test func kavitaSecretsNeverPersist() async throws {
        let harness = Harness(); defer { harness.clean() }
        let key = "KAVITA_SENTINEL"
        let feed = Data("""
        <feed xmlns="http://www.w3.org/2005/Atom"><title>Kavita</title>
        <link rel="http://opds-spec.org/sort/new" href="/api/opds/\(key)/recently-added"/>
        </feed>
        """.utf8)
        let model = harness.model(Probe(replies: ["/api/opds/{key}": feed]))
        model.beginAdd(); model.address = "https://nas.local/api/opds/\(key)"
        model.password = "PASSWORD_SENTINEL"
        #expect(await model.testAndSave())
        let record = try #require(try await harness.store.records().first)
        let json = try String(contentsOf: harness.directory.appendingPathComponent("servers.json"), encoding: .utf8)
        for secret in [key, "PASSWORD_SENTINEL"] {
            #expect(!json.contains(secret))
            #expect(!String(describing: record).contains(secret))
            #expect(!String(reflecting: record).contains(secret))
            #expect(!model.resolvedAddress.contains(secret))
            #expect(!String(describing: harness.defaults.defaults.dictionaryRepresentation()).contains(secret))
        }
        #expect(record.catalogURL.path.contains("{key}"))
        #expect(record.catalog?.newTitlesURL?.path.contains("{key}") == true)
        #expect(try await harness.credentials.load(serverID: record.id)?.pathKey == key)
    }

    @Test func editPreservesIdentityAndRemoveKeepsReadingData() async throws {
        let harness = Harness(); defer { harness.clean() }
        let model = harness.model(Probe(replies: ["": root]))
        model.beginAdd(); model.address = "https://nas.local"; model.authMode = .none
        #expect(await model.testAndSave())
        let record = try #require(model.records.first)
        let source = try #require(harness.registry.source(id: record.sourceID) as? ServerSource)
        let manga = ServerTestFeed.manga(source)
        let works = WorkStore(directory: harness.directory)
        let library = LibraryStore(defaults: harness.defaults.defaults, works: works)
        library.toggle(manga)
        let history = HistoryStore(defaults: harness.defaults.defaults, works: works)
        history.record(manga: manga, chapter: Chapter(id: "book", number: "1", title: nil),
                       position: ReadingPosition(page: 1), pageCount: 2)
        await model.beginEdit(record)
        model.address = "https://moved.local"; model.name = "Moved"
        #expect(await model.testAndSave())
        #expect(model.records.first?.id == record.id)
        #expect(model.records.first?.name == "Moved")
        #expect(await model.remove(record))
        harness.registry.setInstalledSources([])
        #expect(harness.registry.source(for: manga) == nil)
        #expect(library.contains(manga))
        #expect(history.latestEntry(forManga: manga.id) != nil)
        history.flush()
        let reopenedWorks = WorkStore(directory: harness.directory)
        #expect(LibraryStore(defaults: harness.defaults.defaults, works: reopenedWorks).contains(manga))
        #expect(HistoryStore(defaults: harness.defaults.defaults, works: reopenedWorks).latestEntry(forManga: manga.id) != nil)
        #expect(try await harness.credentials.load(serverID: record.id) == nil)
        #expect(try await harness.store.knownServerIDs().contains(record.id))
    }

    @Test func addingARemovedServerAgainReconnectsItsTitles() async throws {
        let harness = Harness(); defer { harness.clean() }
        let model = harness.model(Probe(replies: ["": root]))
        model.beginAdd(); model.address = "https://nas.local"; model.authMode = .none
        #expect(await model.testAndSave())
        let first = try #require(model.records.first)
        #expect(await model.remove(first))
        #expect(harness.registry.source(id: first.sourceID) == nil)

        model.beginAdd(); model.address = "https://nas.local"; model.authMode = .none
        #expect(await model.testAndSave())
        #expect(model.records.map(\.id) == [first.id])
        #expect(harness.registry.source(id: first.sourceID) != nil)

        // The same address while the first is still there is a second server.
        model.beginAdd(); model.address = "https://nas.local"; model.authMode = .none
        #expect(await model.testAndSave())
        #expect(Set(model.records.map(\.id)).count == 2)
    }

    @Test func restoreDoesNotProbeAndCorruptStoreIsIsolated() async throws {
        let harness = Harness(); defer { harness.clean() }
        let record = ServerRecord(name: "Offline", catalogURL: URL(string: "https://nas.local")!)
        try await harness.store.upsert(record)
        let probe = Probe(replies: [:])
        let model = harness.model(probe)
        await model.load()
        #expect(await probe.paths.isEmpty)
        #expect(harness.registry.source(id: record.sourceID) != nil)
        try Data("corrupt".utf8).write(to: harness.directory.appendingPathComponent("servers.json"))
        await model.load()
        #expect(model.errorMessage != nil)
        #expect(harness.registry.source(id: "local") != nil)
    }

    @Test func staleProbeCannotSaveChangedOrCancelledDraft() async throws {
        let harness = Harness(); defer { harness.clean() }
        let probe = SuspendedProbe(data: root)
        let model = harness.model(probe)
        model.beginAdd(); model.address = "https://nas.local"; model.authMode = .none
        let operation = Task { await model.testAndSave() }
        await probe.started()
        model.cancel()
        model.beginAdd(); model.address = "https://different.local"
        await probe.resume()
        #expect(!(await operation.value))
        #expect(try await harness.store.records().isEmpty)
    }

    @Test func cancelDuringProbeSavesNothing() async throws {
        let harness = Harness(); defer { harness.clean() }
        let probe = SuspendedProbe(data: root)
        let model = harness.model(probe)
        model.beginAdd(); model.address = "https://nas.local"; model.password = "CANCELLED_SECRET"
        let id = model.draftID
        let operation = Task { await model.testAndSave() }
        await probe.started()
        model.cancel()
        operation.cancel()
        // A transport may deliver a successful response even after cancellation.
        await probe.resume()
        #expect(!(await operation.value))
        #expect(try await harness.store.records().isEmpty)
        #expect(try await harness.credentials.load(serverID: id) == nil)
        #expect(harness.registry.sources.map(\.id) == ["local"])
        #expect(!model.isBusy)
    }

    @Test func restoredSearchCapabilityAndKeyFreeTemplateSurviveRelaunch() async throws {
        let harness = Harness(); defer { harness.clean() }
        let key = "KAVITA_SEARCH_SECRET"
        let root = Data("""
        <feed xmlns="http://www.w3.org/2005/Atom"><title>Searchable</title>
        <link rel="search" href="/api/opds/\(key)/search.xml"/></feed>
        """.utf8)
        let search = Data("""
        <OpenSearchDescription xmlns="http://a9.com/-/spec/opensearch/1.1/">
        <Url type="application/atom+xml" template="https://nas.local/api/opds/\(key)/search?q={searchTerms}"/>
        </OpenSearchDescription>
        """.utf8)
        let model = harness.model(Probe(replies: ["/api/opds/{key}": root, "/api/opds/\(key)/search.xml": search]))
        model.beginAdd(); model.address = "https://nas.local/api/opds/\(key)"; model.authMode = .none
        #expect(await model.testAndSave())
        let record = try #require(model.records.first)
        #expect(!String(data: try JSONEncoder().encode(record), encoding: .utf8)!.contains(key))
        let restored = harness.model(Probe(replies: [:]))
        await restored.load()
        let source = try #require(harness.registry.source(id: record.sourceID) as? ServerSource)
        #expect(source.supportsSearch)
        let url = try #require(try source.catalog.search?.url(query: "A & B", relativeTo: record.catalogURL))
        #expect(url.path.contains("{key}"))
        #expect(URLComponents(url: url, resolvingAgainstBaseURL: true)?.queryItems?.first?.value == "A & B")
    }

    @Test func noneAuthDeletesOldPassword() async throws {
        let harness = Harness(); defer { harness.clean() }
        let model = harness.model(Probe(replies: ["": root]))
        model.beginAdd(); model.address = "https://nas.local"; model.password = "SENTINEL"
        #expect(await model.testAndSave())
        let record = try #require(model.records.first)
        #expect(try await harness.credentials.load(serverID: record.id)?.password == "SENTINEL")
        await model.beginEdit(record); model.authMode = .none
        #expect(await model.testAndSave())
        #expect(try await harness.credentials.load(serverID: record.id)?.password == nil)
        #expect(model.records.first?.authMode == ServerAuthMode.none)
    }

    @Test func productionGraphSharesAuthorizationAndSignInState() async throws {
        let harness = Harness(); defer { harness.clean() }
        let graph = AppComposition(defaults: harness.defaults.defaults, directory: harness.directory,
            registry: harness.registry, serverCredentials: harness.credentials,
            serverTransport: { _, _ in Probe(replies: ["": Data("""
                <feed xmlns="http://www.w3.org/2005/Atom"><title>Live graph</title></feed>
                """.utf8)]) })
        let model = graph.serverSettings
        model.beginAdd(); model.address = "https://nas.local"; model.username = "reader"; model.password = "PASSWORD_SENTINEL"
        #expect(await model.testAndSave())
        let record = try #require(model.records.first)
        let url = URL(string: "https://nas.local/pages/1")!
        let authorizer = graph.imageCache.serverAuthorizer
        let decision = await authorizer.authorization(for: url, sourceID: QualifiedSourceID(rawValue: record.sourceID))
        guard case .authorized(let request) = decision else { Issue.record("Saved server failed authorization"); return }
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Basic " + Data("reader:PASSWORD_SENTINEL".utf8).base64EncodedString())
        let foreign = await authorizer.authorization(for: url, sourceID: QualifiedSourceID(rawValue: "extension:foreign"))
        guard case .refused = foreign else { Issue.record("Foreign Source acquired server credentials"); return }
        await authorizer.signInRequired(for: QualifiedSourceID(rawValue: record.sourceID))
        #expect(model.connectionState.value(for: record.id) == "Sign in again")
        #expect(await model.remove(record))
        let removed = await authorizer.authorization(for: url, sourceID: QualifiedSourceID(rawValue: record.sourceID))
        guard case .refused = removed else { Issue.record("Removed server retained image authority"); return }
    }

    @Test func noSearchCannotDispatchFromViewModel() async {
        let source = ServerTestFeed.source(transport: ServerFixtureTransport([:]))
        let search = SearchViewModel(source: source, debounce: .zero)
        search.queryChanged("private title")
        search.retry()
        #expect(!search.hasSearched)
        #expect(search.loader.items.isEmpty)
    }

    @Test func credentialFailureDoesNotSaveOrRegister() async throws {
        let harness = Harness(); defer { harness.clean() }
        let model = harness.model(Probe(replies: ["": root]))
        model.beginAdd(); model.address = "https://nas.local"; model.password = "SENTINEL"
        harness.secrets.fails = true
        #expect(!(await model.testAndSave()))
        #expect(try await harness.store.records().isEmpty)
        #expect(harness.registry.sources.map(\.id) == ["local"])
        #expect(!model.canSaveAnyway)
    }

    @Test func feedStateReportsSuccessAndSignInFailure() async throws {
        let state = ServerConnectionState()
        let id = UUID()
        let transport = ServerObservedTransport(transport: Probe(replies: ["": root]), id: id, state: state)
        _ = try await transport.get(URL(string: "https://nas.local")!)
        #expect(state.value(for: id) == "Reachable")
        let failure = ServerObservedTransport(transport: Probe(replies: [:], failure: .unauthorized), id: id, state: state)
        await #expect(throws: ServerError.unauthorized) { _ = try await failure.get(URL(string: "https://nas.local")!) }
        #expect(state.value(for: id) == "Sign in again")
    }

    @Test func savedServerShowsNoStatusUntilContactedAfterLaunch() async throws {
        let harness = Harness(); defer { harness.clean() }
        let model = harness.model(Probe(replies: ["": root]))
        model.beginAdd(); model.address = "https://nas.local"; model.authMode = .none
        #expect(await model.testAndSave())
        let checked = try #require(model.records.first)
        let failing = harness.model(Probe(replies: [:]))
        failing.beginAdd(); failing.address = "https://offline.local"; failing.authMode = .none
        #expect(!(await failing.testAndSave()))
        #expect(await failing.saveAnyway())
        let unchecked = try #require(try await harness.store.records().first { $0.id != checked.id })
        // A relaunch starts with a fresh connection state and never probes on restore.
        let relaunched = harness.model(Probe(replies: [:]))
        await relaunched.load()
        let state = relaunched.connectionState
        #expect(state.value(for: checked) == "")
        #expect(state.value(for: checked.id) == "")
        #expect(state.value(for: unchecked) == "Can't reach")
        state.update(unchecked.id, state: .reachable)
        #expect(state.value(for: unchecked) == "Reachable")
        state.update(checked.id, state: .unreachable)
        #expect(state.value(for: checked) == "Can't reach")
        state.update(checked.id, state: .needsSignIn)
        #expect(state.value(for: checked) == "Sign in again")
    }

    @Test func editToAnotherOriginNeverSendsOrKeepsStoredSecrets() async throws {
        for moved in ["https://evil.example/api/opds/{key}", "https://nas.local:8443/api/opds/{key}",
                      "http://nas.local/api/opds/{key}"] {
            let harness = Harness(); defer { harness.clean() }
            let log = CredentialLog()
            let saved = try await harness.savedKavita(log: log)
            let model = harness.model(Probe(replies: [:]), log: log)
            await model.beginEdit(saved)
            #expect(model.password == "OLD_SECRET")
            await log.reset()
            model.address = moved
            #expect(model.password.isEmpty)
            #expect(!(await model.testAndSave()))
            #expect(await model.saveAnyway())
            let sent = await log.credentials
            #expect(!sent.isEmpty)
            #expect(sent.allSatisfy { $0.password != "OLD_SECRET" && $0.pathKey != "KEY_SECRET" })
            let stored = try await harness.credentials.load(serverID: saved.id)
            #expect(stored?.password != "OLD_SECRET")
            #expect(stored?.pathKey != "KEY_SECRET")
        }
    }

    @Test(arguments: [false, true]) func typedPasswordIsUsedAtAnotherOrigin(typedFirst: Bool) async throws {
        let harness = Harness(); defer { harness.clean() }
        let log = CredentialLog()
        let saved = try await harness.savedKavita(log: log)
        let model = harness.model(Probe(replies: ["": root]), log: log)
        await model.beginEdit(saved)
        if typedFirst { model.password = "NEW_SECRET" }
        model.address = "https://moved.example"
        if !typedFirst { model.password = "NEW_SECRET" }
        #expect(model.password == "NEW_SECRET")
        await log.reset()
        #expect(await model.testAndSave())
        #expect(await log.credentials.map(\.password) == ["NEW_SECRET"])
        let stored = try await harness.credentials.load(serverID: saved.id)
        #expect(stored == ServerCredential(password: "NEW_SECRET", pathKey: nil))
    }

    @Test func sameOriginEditKeepsStoredSecretsWithoutRetyping() async throws {
        let harness = Harness(); defer { harness.clean() }
        let log = CredentialLog()
        let saved = try await harness.savedKavita(log: log)
        let model = harness.model(Probe(replies: ["/api/opds/{key}": kavitaRoot]), log: log)
        await model.beginEdit(saved)
        // Passing through another origin while typing hides the password; returning restores it.
        model.address = "https://nas.loca/api/opds/{key}"
        #expect(model.password.isEmpty)
        model.address = ""
        #expect(model.password.isEmpty)
        model.address = "HTTPS://NAS.local:443/api/opds/{key}"
        #expect(model.password == "OLD_SECRET")
        model.name = "Renamed"
        await log.reset()
        #expect(await model.testAndSave())
        #expect(await log.credentials == [ServerCredential(password: "OLD_SECRET", pathKey: "KEY_SECRET")])
        #expect(try await harness.credentials.load(serverID: saved.id)
            == ServerCredential(password: "OLD_SECRET", pathKey: "KEY_SECRET"))
    }

    @MainActor private final class Harness {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let defaults = TestDefaults("server-settings")
        let secrets = ServerTestSecrets()
        lazy var credentials = ServerCredentialStore(dataStore: secrets,
            markerStore: MALInMemoryInstallationMarkerStore(marker: "installed"))
        lazy var store = ServerStore(directory: directory)
        lazy var registry = SourceRegistry(sources: [LocalSource()], defaults: defaults.defaults)
        func clean() { try? FileManager.default.removeItem(at: directory); defaults.remove() }
        func model(_ transport: any ServerTransport) -> ServerSettingsViewModel {
            ServerSettingsViewModel(store: store, credentials: credentials, registry: registry,
                                    makeTransport: { _, _ in transport })
        }
        func model(_ transport: any ServerTransport, log: CredentialLog) -> ServerSettingsViewModel {
            ServerSettingsViewModel(store: store, credentials: credentials, registry: registry,
                                    makeTransport: { _, credential in
                                        LoggingTransport(transport: transport, credential: credential, log: log)
                                    })
        }
        /// A Kavita-style server saved with a password and a path key.
        func savedKavita(log: CredentialLog) async throws -> ServerRecord {
            let model = model(Probe(replies: ["/api/opds/{key}": kavitaRoot]), log: log)
            model.beginAdd(); model.address = "https://nas.local/api/opds/KEY_SECRET"; model.password = "OLD_SECRET"
            #expect(await model.testAndSave())
            let record = try #require(model.records.first)
            #expect(try await credentials.load(serverID: record.id) == ServerCredential(password: "OLD_SECRET", pathKey: "KEY_SECRET"))
            return record
        }
    }
}

private let kavitaRoot = Data("""
<feed xmlns="http://www.w3.org/2005/Atom"><title>Kavita</title></feed>
""".utf8)

private actor CredentialLog {
    private(set) var credentials: [ServerCredential] = []
    func append(_ credential: ServerCredential) { credentials.append(credential) }
    func reset() { credentials = [] }
}

/// Records the credential each request is made with, then delegates.
private struct LoggingTransport: ServerTransport {
    let transport: any ServerTransport
    let credential: ServerCredential
    let log: CredentialLog
    func get(_ url: URL) async throws -> Data {
        await log.append(credential)
        return try await transport.get(url)
    }
}

private actor Probe: ServerTransport {
    let replies: [String: Data]
    let failure: ServerError
    private(set) var paths: [String] = []
    init(replies: [String: Data], failure: ServerError = .unreachable) { self.replies = replies; self.failure = failure }
    func get(_ url: URL) throws -> Data {
        paths.append(url.path)
        guard let data = replies[url.path] else { throw failure }
        return data
    }
}

private actor SuspendedProbe: ServerTransport {
    let data: Data
    var pending: CheckedContinuation<Void, Never>?
    var start: CheckedContinuation<Void, Never>?
    var didStart = false
    init(data: Data) { self.data = data }
    func get(_ url: URL) async -> Data {
        didStart = true; start?.resume(); start = nil
        await withCheckedContinuation { pending = $0 }
        return data
    }
    func started() async { if !didStart { await withCheckedContinuation { start = $0 } } }
    func resume() { pending?.resume(); pending = nil }
}
