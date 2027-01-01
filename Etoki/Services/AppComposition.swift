//
//  AppComposition.swift
//  Etoki
//
//  The app's object graph, built in one place.
//
//  Extracted out of `EtokiApp.init` on 2026-08-08 for one reason: the wiring had no
//  test. Several of the claims this file makes are *by construction* — "one owner of the
//  rate limiter", "one owner of the attempt records" — and a claim by construction is only
//  true while the construction says so. Deleting an argument here breaks none of the 433
//  tests that existed before this file did, because every one of them builds its own graph.
//
//  Storage is injectable so a test can build the real graph against a temp directory and
//  an isolated `UserDefaults`, and then assert on behaviour rather than on shape. Production
//  passes nothing and gets the defaults each store already had.
//

import Foundation
import SwiftUI
import CryptoKit

private struct ExtensionCompositionEnvironmentKey: EnvironmentKey {
    static let defaultValue: AppComposition.ExtensionComposition? = nil
}

private struct ExtensionStorageErrorEnvironmentKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

private struct MALDetailStoreEnvironmentKey: EnvironmentKey {
    static let defaultValue = MALDetailStore()
}

private struct MALSourceChoiceStoreEnvironmentKey: EnvironmentKey {
    static let defaultValue = MALSourceChoiceStore()
}

private struct MALDetailFetchEnvironmentKey: EnvironmentKey {
    static let defaultValue: @Sendable (Int) async throws -> MyAnimeListMangaDetail = {
        try await MyAnimeListAPI.mangaDetail(id: $0)
    }
}

private struct AniListReceptionEnvironmentKey: EnvironmentKey {
    static let defaultValue: @Sendable (Int) async -> AniListReception? = { _ in nil }
}

private struct EntityResolutionStoreEnvironmentKey: EnvironmentKey {
    static let defaultValue = EntityResolutionStore.shared
}

private struct ReadMALListEnvironmentKey: EnvironmentKey {
    static let defaultValue: () async throws -> MALList = { MALList(entries: [], isCutShort: false) }
}

private struct ListingCountCacheEnvironmentKey: EnvironmentKey {
    static let defaultValue = ListingCountCache()
}

private struct LocalMatchingCoordinatorEnvironmentKey: EnvironmentKey {
    static let defaultValue: LocalMatchingCoordinator? = nil
}
private struct MALEntityResolverEnvironmentKey: EnvironmentKey {
    static let defaultValue: MALEntityResolver? = nil
}

extension EnvironmentValues {
    var extensionComposition: AppComposition.ExtensionComposition? {
        get { self[ExtensionCompositionEnvironmentKey.self] }
        set { self[ExtensionCompositionEnvironmentKey.self] = newValue }
    }

    var extensionStorageError: String? {
        get { self[ExtensionStorageErrorEnvironmentKey.self] }
        set { self[ExtensionStorageErrorEnvironmentKey.self] = newValue }
    }

    var malDetailStore: MALDetailStore {
        get { self[MALDetailStoreEnvironmentKey.self] }
        set { self[MALDetailStoreEnvironmentKey.self] = newValue }
    }

    var malSourceChoiceStore: MALSourceChoiceStore {
        get { self[MALSourceChoiceStoreEnvironmentKey.self] }
        set { self[MALSourceChoiceStoreEnvironmentKey.self] = newValue }
    }

    var malDetailFetch: @Sendable (Int) async throws -> MyAnimeListMangaDetail {
        get { self[MALDetailFetchEnvironmentKey.self] }
        set { self[MALDetailFetchEnvironmentKey.self] = newValue }
    }

    /// A title's AniList score and reviews, by MyAnimeList id.
    var aniListReception: @Sendable (Int) async -> AniListReception? {
        get { self[AniListReceptionEnvironmentKey.self] }
        set { self[AniListReceptionEnvironmentKey.self] = newValue }
    }

    var entityResolutionStore: EntityResolutionStore {
        get { self[EntityResolutionStoreEnvironmentKey.self] }
        set { self[EntityResolutionStoreEnvironmentKey.self] = newValue }
    }

    var readMALList: () async throws -> MALList {
        get { self[ReadMALListEnvironmentKey.self] }
        set { self[ReadMALListEnvironmentKey.self] = newValue }
    }

    var listingCountCache: ListingCountCache {
        get { self[ListingCountCacheEnvironmentKey.self] }
        set { self[ListingCountCacheEnvironmentKey.self] = newValue }
    }

    var localMatchingCoordinator: LocalMatchingCoordinator? {
        get { self[LocalMatchingCoordinatorEnvironmentKey.self] }
        set { self[LocalMatchingCoordinatorEnvironmentKey.self] = newValue }
    }
    var malEntityResolver: MALEntityResolver? {
        get { self[MALEntityResolverEnvironmentKey.self] }
        set { self[MALEntityResolverEnvironmentKey.self] = newValue }
    }
}

/// The app-wide stores, the upgrade queue and the recommendation engine, wired together.
///
/// A `struct` of `let`s rather than an object: it has no behaviour of its own, and the
/// lifetimes that matter are the ones inside it (`@StateObject` in `EtokiApp`, and
/// the two actors below, which must outlive a rail build).
@MainActor
struct AppComposition {
    let library: LibraryStore
    let history: HistoryStore
    let taste: TasteProfileStore
    let works: WorkStore
    let analyticsConsent: AnalyticsConsentStore
    let analytics: AnalyticsRecorder
    let analyticsUploader: AnalyticsUploader?
    let coOccurrenceStore: CoOccurrenceStore
    let coOccurrenceEnabled: Bool
    let engine: RecommendationEngine
    let queue: MetadataUpgradeQueue
    let localFolderBookmarks: LocalFolderBookmarkStore
    let localMatching: LocalMatchingCoordinator
    let malEntityResolver: MALEntityResolver
    let localMatchStore: LocalMatchStore
    let localDetailsStore: LocalDetailsStore
    let localDetails: LocalDetailsCoordinator
    let updates: UpdateStateStore
    let widgetSnapshots: WidgetSnapshotPublisher
    let refresh: LibraryRefreshCoordinator
    let notifier: UpdateNotifier
    let notificationPrompt: NotificationAuthorizationPrompt
    let scheduler: UpdateScheduler
    /// Where a tapped new-chapter notification lands (#343). The notifier's `openWork`
    /// writes it and the Library tab observes it.
    let workNavigator: WorkNavigator
    /// Set as `UNUserNotificationCenter.current().delegate` at launch; held here because
    /// that property is weak.
    let notificationDelegate: UpdateNotificationDelegate
    let notificationActions: NotificationActionHandler

    /// The one attempt memory. Exposed because it is *shared* — see `init` — and a shared
    /// instance is exactly the kind of thing a test needs to reach to prove the sharing.
    let attempts: UpgradeAttemptMemory

    /// Fulfillment (ADR-0004): which Listing a Work opens with. The count cache is held
    /// here rather than inside the coordinator for the same reason the limiter and the
    /// attempt memory are — "one owner of the counts" is only true by construction if there
    /// is one instance to point at. The preference store is observable and belongs in the
    /// environment, because both Settings and the detail page write to it.
    let listingCounts: ListingCountCache
    let sourcePreferences: SourcePreferenceStore
    /// Per-Work reading mode over a default (ADR-0026). Observable and written from the
    /// reader and Settings, so it belongs in the environment.
    let backup: LibraryBackupController
    let readingModes: ReadingModeStore

    /// Which cover each Work shows (ADR-0031). Views and the widgets both read it.
    let coverChoices: CoverChoiceStore
    let fulfillment: FulfillmentCoordinator
    let workSources: WorkSourcesCoordinator

    /// The registry this graph was built with — `SourceRegistry.shared` in production, an
    /// injected one under a UI-test fixture. Exposed because views were reaching for the
    /// singleton directly, which is correct in production and silently wrong whenever the
    /// graph was built with a different registry: source lookups missed, names fell back to
    /// raw ids, and the detail page resolved a source it could not reach.
    let registry: SourceRegistry

    /// Installed Sources (Phase 4), or `nil` when the host's extension storage could not
    /// be opened — the one failure below that has nowhere honest to go, since a Source
    /// without `host.storage` and an eraser without a store are both broken promises.
    /// Views never need this: what they browse is `registry`, which the registrar keeps
    /// current. It is held here so the registrar, the installer and the store live for
    /// the app's lifetime and so a test can drive an install through the real graph.
    let extensions: ExtensionComposition?
    let extensionStorageError: String?
    let hostRateLimiters: HostRateLimiterRegistry
    /// Sends image-load reports through `hostRateLimiters` (ADR-0003 Amendment 9).
    let imageLoadReporter: ImageLoadReporter
    /// The graph's image cache. Views read it from the environment (`\.imageCache`);
    /// `ImageCache.shared` survives only as that key's default for previews.
    let imageCache: ImageCache
    /// Downloaded chapters and their queue (ADR-0034).
    let downloads: DownloadCenter
    /// Adds and takes back an import from a reader's MyAnimeList list (ADR-0036).
    let libraryImporter: LibraryImporter
    /// Reads that list, once, when the reader asks.
    let readMALList: () async throws -> MALList
    let serverSettings: ServerSettingsViewModel
    let malDetailStore: MALDetailStore
    let malSourceChoiceStore: MALSourceChoiceStore
    let malDetailFetch: @Sendable (Int) async throws -> MyAnimeListMangaDetail
    let entityResolutionStore: EntityResolutionStore
    let aniListReceptions: AniListReceptionCache

    /// The extension subsystem's four owners, built together because they share one
    /// `SourceLifecycleRegistry`: the installer drives it, the registrar mirrors it.
    @MainActor
    struct ExtensionComposition {
        let repositories: RepositoryStore
        let installer: ExtensionInstaller
        let host: ExtensionHostCapabilityFactory
        let registrar: ExtensionSourceRegistrar
        /// Where Settings' install sheet plugs in. Declines until then.
        let adultAcknowledgement: AdultInstallAcknowledgementHandle
        let repositoryTrust: RepositoryTrustHandle
        let migrationDirectory: URL
        let migrationDefaults: UserDefaults
        var updates: RepositoryUpdateCoordinator?

        func legacyDataID(for record: InstalledSourceRecord) -> String? {
            guard let legacyID = InstalledSourceIDMigration.legacyID(for: record.localId),
                  legacyID != record.qualifiedId.rawValue,
                  InstalledSourceIDMigration.hasLegacyData(legacyID,
                                                           directory: migrationDirectory,
                                                           defaults: migrationDefaults) else { return nil }
            return legacyID
        }

        /// The legacy identities that still have saved data. It reads and parses the
        /// persisted stores, so callers compute it once rather than per view update.
        func legacyIDsWithData() -> Set<String> {
            Set(InstalledSourceIDMigration.legacyIDs.filter { legacyID in
                InstalledSourceIDMigration.hasLegacyData(legacyID, directory: migrationDirectory,
                                                         defaults: migrationDefaults)
            })
        }

        func requestLegacyDataMigration(for record: InstalledSourceRecord) {
            guard let legacyID = legacyDataID(for: record) else { return }
            InstalledSourceIDMigration.request(legacyID: legacyID, installed: record,
                                               defaults: migrationDefaults)
        }

        /// Retires the WeebCentral package that Amendment 5 builds installed from the app
        /// bundle (ADR-0003 Amendment 6). Its repository is removed the ordinary way, which
        /// uninstalls the Source and deletes its script while keeping its Listings, pins and
        /// history dormant for the reader to reconnect (Amendment 7). Idempotent: a removed
        /// record is no longer active, and a device that never had one has nothing to do.
        /// Returns the installer's sentence if the record could not be retired.
        @discardableResult
        func retireBundledSources() -> String? {
            let id = BundledRepositories.weebCentralRepositoryID
            guard repositories.repository(id)?.state == .active else { return nil }
            do {
                try installer.removeRepository(id)
                return nil
            } catch {
                return error.localizedDescription
            }
        }
    }

    /// The AniList pool's two caches (ADR-0011). Held here, not built inside `makeProvider`,
    /// because both are **actors whose state must outlive a rail build**: `AniListPoolStore`
    /// holds the in-flight refresh and the superseded-seeds guard, and a fresh instance per
    /// rebuild would mean no refresh is ever "in flight", the dedupe slice 3 tested would be
    /// silently dead, and the pool would never warm.
    let vocabularyStore: TagVocabularyStore
    let poolStore: AniListPoolStore

    /// The MyAnimeList account, and the progress subsystem behind it. The account store is
    /// observable and belongs in the environment for Settings; the coordinator and the
    /// outbox are not — they publish nothing, and a view that could reach them could only
    /// misuse them (ADR-0010). They are held here so they live for the app's lifetime.
    let account: MALAccountStore
    let malProgress: MALProgressCoordinator
    let malOutbox: MALProgressOutbox
    let aniListAccount: AniListAccountStore
    let aniListProgress: MALProgressCoordinator

    /// The redirect this app registers with MyAnimeList. One spelling, used by both the
    /// authorization URL and the token exchange; MAL matches it exactly.
    static let malRedirectURI = "mangareader://oauth/mal"

    /// A MAL account isolated from this device's real one. UI tests that assert the
    /// signed-out section need it: they otherwise read the developer's actual Keychain and
    /// preferences, so the assertion passes on fresh CI and fails on any machine that has
    /// ever signed in. Both halves are required — see `MALInMemoryAccountPreferenceStore`.
    static func ephemeralMALAccount() -> (MALCredentialStore, MALAccountPreferenceStore) {
        (MALCredentialStore(dataStore: MALInMemoryCredentialDataStore(),
                            markerStore: MALInMemoryInstallationMarkerStore()),
         MALInMemoryAccountPreferenceStore())
    }

#if DEBUG
    struct RepositorySettingsUITestTransport: RepositoryTransport {
        private static let script = Data("registerEngine('madara', {});".utf8)
        private static let scriptURL = URL(string: "https://fixture.invalid/engine.js")!
        private static let declaration = JSONValue.object([
            "localId": .string("fixture"), "name": .string("Fixture Source"),
            "engine": .string("madara"), "configuration": .object([:]),
            "adult": .string("mixed"),
            "capabilities": .object(["search": .bool(true), "popular": .bool(true),
                                      "detail": .bool(true), "chapters": .bool(true), "pages": .bool(true)]),
            "languages": .object(["mode": .string("fixed"), "values": .array([.string("en")])]),
            "network": .object(["httpOrigins": .array([.string("https://fixture.invalid")])]),
            "hostAPI": .object(["minimum": .string("1.0"), "maximumExclusive": .string("2.0")])
        ])
        /// A general-content Source with nothing further to disclose: its sheet is the install notice alone.
        private static let plainDeclaration = JSONValue.object([
            "localId": .string("plain"), "name": .string("Plain Source"),
            "engine": .string("madara"), "configuration": .object([:]), "adult": .string("none"),
            "capabilities": .object(["search": .bool(true), "popular": .bool(true),
                                      "detail": .bool(true), "chapters": .bool(true), "pages": .bool(true)]),
            "languages": .object(["mode": .string("fixed"), "values": .array([.string("en")])]),
            "network": .object(["httpOrigins": .array([.string("https://fixture.invalid")])]),
            "hostAPI": .object(["minimum": .string("1.0"), "maximumExclusive": .string("2.0")])
        ])
        /// A general-content Source that declares image-load reports, so a UI test can put the
        /// Amendment 10 sheet on screen. The endpoint is never reached: nothing here loads a page.
        private static let reportingDeclaration = JSONValue.object([
            "localId": .string("reporting"), "name": .string("Reporting Source"),
            "engine": .string("madara"), "configuration": .object([:]),
            "adult": .string("none"),
            "capabilities": .object(["search": .bool(true), "popular": .bool(true),
                                      "detail": .bool(true), "chapters": .bool(true), "pages": .bool(true)]),
            "languages": .object(["mode": .string("fixed"), "values": .array([.string("en")])]),
            "network": .object([
                "httpOrigins": .array([.string("https://fixture.invalid")]),
                "assetOrigins": .array([.string("https://fixture.invalid")]),
                "imageLoadReports": .object(["endpoint": .string("https://fixture.invalid/report"),
                                             "origins": .array([.string("https://fixture.invalid")])])
            ]),
            "hostAPI": .object(["minimum": .string("1.3"), "maximumExclusive": .string("2.0")])
        ])

        private static let refererDeclaration = JSONValue.object([
            "localId": .string("referer"), "name": .string("Referer Source"),
            "engine": .string("madara"), "configuration": .object([:]), "adult": .string("none"),
            "capabilities": .object(["search": .bool(true), "popular": .bool(true), "detail": .bool(true),
                                      "chapters": .bool(true), "pages": .bool(true)]),
            "languages": .object(["mode": .string("fixed"), "values": .array([.string("en")])]),
            "network": .object([
                "httpOrigins": .array([.string("https://fixture.invalid")]),
                "assetOrigins": .array([.string("https://images.fixture.invalid")]),
                "imageReferer": .object(["origin": .string("https://fixture.invalid"),
                                          "destinations": .array([.string("https://images.fixture.invalid")])])
            ]),
            "hostAPI": .object(["minimum": .string("1.6"), "maximumExclusive": .string("2.0")])
        ])

        private static let longRefererDeclaration: JSONValue = {
            let hosts = (1...32).map { JSONValue.string(String(format: "https://img%02d.fixture.invalid", $0)) }
            return .object([
                "localId": .string("referer-long"), "name": .string("Long Referer Source"),
                "engine": .string("madara"), "configuration": .object([:]), "adult": .string("mixed"),
                "capabilities": .object(["search": .bool(true), "popular": .bool(true), "detail": .bool(true),
                                          "chapters": .bool(true), "pages": .bool(true)]),
                "languages": .object(["mode": .string("fixed"), "values": .array([.string("en")])]),
                "network": .object([
                    "httpOrigins": .array([.string("https://fixture.invalid")]),
                    "assetOrigins": .array(hosts),
                    "imageReferer": .object(["origin": .string("https://fixture.invalid"), "destinations": .array(hosts)]),
                    "imageLoadReports": .object(["endpoint": .string("https://fixture.invalid/report"),
                                                  "origins": .array([hosts[0]])])
                ]),
                "hostAPI": .object(["minimum": .string("1.6"), "maximumExclusive": .string("2.0")])
            ])
        }()

        var includesPlainSource = false
        /// With `includesReportingSource`, the index also lists `reporting`. Off by default:
        /// `LiveUITestRepositoryInstall` installs every listed Source.
        var includesReportingSource = false
        var includesRefererSource = false
        var includesLongRefererSource = false
        var includesSignedIndex = false
        var offeredVersion = 1
        var rotatesKey = false
        var addsReports = false

        private var index: RepositoryIndex {
            var sources = [RepositorySourceRecord(rawJSON: Self.declaration, localID: "fixture")]
            if includesPlainSource {
                sources.append(RepositorySourceRecord(rawJSON: Self.plainDeclaration, localID: "plain"))
            }
            if includesReportingSource {
                sources.append(RepositorySourceRecord(rawJSON: Self.reportingDeclaration, localID: "reporting"))
            }
            if includesRefererSource {
                sources.append(RepositorySourceRecord(rawJSON: Self.refererDeclaration, localID: "referer"))
            }
            if includesLongRefererSource {
                sources.append(RepositorySourceRecord(rawJSON: Self.longRefererDeclaration, localID: "referer-long"))
            }
            return RepositoryIndex(format: 1, name: "Fixture Repository", bundles: [
                RepositoryBundle(id: "fixture-engine", version: 1, scriptURL: Self.scriptURL,
                                 scriptSHA256: SHA256.hash(data: Self.script).map { String(format: "%02x", $0) }.joined(),
                                 sources: sources)
            ])
        }

        func fetchIndex(at url: URL) async throws -> RepositoryIndexFetchOutcome {
            guard includesSignedIndex else { return .index(index) }
            // A public deterministic test seed; this key must never sign a real repository.
            let oldKey = try Curve25519.Signing.PrivateKey(rawRepresentation: Data(32..<64))
            let key = rotatesKey ? try Curve25519.Signing.PrivateKey(rawRepresentation: Data(0..<32)) : oldKey
            func encoded(_ data: Data) -> String {
                data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
                    .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
            }
            var declarations = index.bundles[0].sources.map(\.rawJSON)
            if addsReports, case .object(var declaration) = declarations[0],
               case .object(var network) = declaration["network"] {
                network["assetOrigins"] = .array([.string("https://fixture.invalid")])
                network["imageLoadReports"] = .object(["endpoint": .string("https://fixture.invalid/report"),
                    "origins": .array([.string("https://fixture.invalid")])])
                declaration["network"] = .object(network)
                declaration["hostAPI"] = .object(["minimum": .string("1.3"),
                    "maximumExclusive": .string("2.0")])
                declarations[0] = .object(declaration)
            }
            var fields: [String: JSONValue] = [
                "format": .int(2), "name": .string(index.name), "sequence": .int(offeredVersion),
                "publicKey": .string(encoded(key.publicKey.rawRepresentation)),
                "bundles": .array([.object([
                    "id": .string("fixture-engine"), "version": .int(offeredVersion), "script": .string("engine.js"),
                    "scriptSHA256": .string(index.bundles[0].scriptSHA256),
                    "sources": .array(declarations)
                ])])
            ]
            if rotatesKey {
                let old = encoded(oldKey.publicKey.rawRepresentation)
                let replacement = encoded(key.publicKey.rawRepresentation)
                let reason = "planned rotation"
                let payload = "{\"publicKey\":\"\(old)\",\"replacement\":\"\(replacement)\",\"reason\":\"\(reason)\"}"
                fields["previousKeys"] = .array([.object(["publicKey": .string(old),
                    "replacement": .string(replacement), "reason": .string(reason),
                    "signature": .string(encoded(try oldKey.signature(for: Data(payload.utf8))))])])
            }
            let bytes = try JSONEncoder().encode(JSONValue.object(fields))
            let document = try RepositoryIndexVerifier.verify(document: bytes,
                signature: Data(encoded(try key.signature(for: bytes)).utf8)).get()
            return .index(try RepositoryIndexValidator.validate(verified: document, indexURL: url).get())
        }
        func fetchScript(at url: URL) async throws -> Data { Self.script }
    }

    /// The account states a UI test can put on screen, for the ones a device cannot be
    /// talked into showing on demand. `signedIn` and `reauthorizationRequired` are reached
    /// through `restore()`'s real branches — a cached profile with a credential, and one
    /// without — so what those two verify is the genuine article. `refreshing` and the
    /// account-switch alert are seeded on the store afterwards (see `MALAccountStore`),
    /// because one waits on a token near expiry and the other on a completed sign-in as a
    /// second user; both triggers stay covered by unit tests.
    enum MALUITestAccountState: String {
        case signedIn = "signed-in"
        case reauthorizationRequired = "reauthorization-required"
        case refreshing
        case accountSwitch = "account-switch"
    }

    /// A stand-in account. Deliberately not the developer's — a screenshot of these states
    /// is an artifact that outlives the run, and it should carry nobody's real name.
    static let malUITestProfile = MALUserIdentity(id: 1_000_001,
                                                 name: "UITestReader",
                                                 pictureURL: nil)

    static func seededMALAccount(
        _ state: MALUITestAccountState
    ) -> (MALCredentialStore, MALAccountPreferenceStore) {
        let (credentials, preferences) = ephemeralMALAccount()
        preferences.save(MALAccountPreferences(profile: malUITestProfile,
                                               syncEnabled: true,
                                               automaticallyAddsTitles: false))
        // No credential is exactly what `restore()` reads as "needs reauthorization"; every
        // other state here is a signed-in one and needs one present.
        if state != .reauthorizationRequired {
            try? credentials.save(MALStoredCredential(tokenType: "Bearer",
                                                      accessToken: "uitest-access",
                                                      refreshToken: "uitest-refresh",
                                                      expiresAt: Date().addingTimeInterval(2_678_400),
                                                      malUserID: malUITestProfile.id))
        }
        return (credentials, preferences)
    }
#endif

    func makeLocalFolderCoordinator(importer: LocalImportViewModel, initiallyInBackground: Bool,
                                    access injectedAccess: (any LocalFolderAccessing)? = nil) -> LocalFolderCoordinator {
        let local = (registry.source(id: LocalSource.sourceID) as? LocalSource)?.store ?? .shared
        let deletion = LocalLibraryDeletion(local: local, library: library, works: works, details: localDetailsStore)
        var access: any LocalFolderAccessing = injectedAccess ?? LocalFolderAccess()
#if DEBUG
        if LocalFolderUITestFixture.isRequested { access = LocalFolderUITestFixture.access }
#endif
        return LocalFolderCoordinator(bookmarks: localFolderBookmarks, initiallyInBackground: initiallyInBackground, access: access,
            local: local, registrar: LocalImportRegistrar(library: library, works: works, readingModes: readingModes,
                                                                    details: localDetailsStore),
            manualImportIsRunning: { importer.isImporting }, deletion: { try await deletion.deleteImportedFile(itemId: $0) })
    }

    // swiftlint:disable function_body_length
    /// The injected seams below all default to the production object. They exist so a
    /// test can build **this** graph — not a hand-rolled imitation of it — without a
    /// Keychain, an AniList request, a MyAnimeList search, or a repository fetch.
    init(defaults: UserDefaults = .standard,
         directory: URL = WorkStore.applicationSupportDirectory(),
         malCredentials: MALCredentialStore? = nil,
         malPreferences: MALAccountPreferenceStore? = nil,
         aniListCredentials: AniListCredentialStore? = nil,
         anilist injectedAniList: AniListAPI? = nil,
         malResolver: MALEntityResolver? = nil,
         entityResolutionStore: EntityResolutionStore? = nil,
         malDetailStore: MALDetailStore? = nil,
         malDetailFetch: @escaping @Sendable (Int) async throws -> MyAnimeListMangaDetail = {
             try await MyAnimeListAPI.mangaDetail(id: $0)
         },
         aniListReception: AniListReceptionCache.Fetch? = nil,
         registry: SourceRegistry? = nil,
         widgetDirectory: URL? = nil,
         imageCache injectedImageCache: ImageCache? = nil,
         serverImageAuthorizer: (any ServerRequestAuthorizing)? = nil,
         serverCredentials: ServerCredentialStore? = nil,
         serverTransport: ServerSettingsViewModel.TransportFactory? = nil,
         serverSavedTransport: (@Sendable (ServerRecord) -> any ServerTransport)? = nil,
         serverImageFetcher: (any URLSessionDataFetching)? = nil,
         repositoryTransport: (any RepositoryTransport)? = nil,
         notifications: NotificationScheduling? = nil,
         malSourceChoiceStore: MALSourceChoiceStore? = nil,
         listingCountDirectory: URL? = nil,
         downloadMonitor: (any DownloadNetworkMonitoring)? = nil,
         coOccurrenceDirectory: URL? = nil,
         analyticsNoticeSuppressed: Bool = false,
         analyticsTransport: (any AnalyticsTransport)? = AnalyticsTransportSelection.current()) {
        // Before the migrations, so a backup from an older version is migrated like any old data.
        let backupService = LibraryBackupService(directory: directory, defaults: defaults)
        let restoreOutcome = backupService.applyStaged()
        let identityMigrationError = Self.runIdentityMigrations(directory: directory, defaults: defaults)
        let resolvedRegistry = registry ?? .shared
        let localLibraryStore = (resolvedRegistry.source(id: LocalSource.sourceID) as? LocalSource)?.store ?? .shared
        let resolvedMALResolver = malResolver ?? MALEntityResolver(
            store: entityResolutionStore ?? .shared,
            source: { resolvedRegistry.externalIdResolutionSource })
        // Built first: the three commitment paths below (read, save, feedback) all
        // mint into it, so they must share this one instance (ADR-0007).
        let wk = WorkStore(directory: directory)
        let lib = LibraryStore(defaults: defaults, works: wk)
        let analyticsConsent = AnalyticsConsentStore(defaults: defaults,
                                                     noticeSuppressed: analyticsNoticeSuppressed)
        let coStore = CoOccurrenceStore(directory: coOccurrenceDirectory ?? CoOccurrenceStore.cachesDirectory())
        // Withdrawing consent deletes the downloaded table. The store holds the observation:
        // this struct is gone once `EtokiApp` has copied the fields it keeps.
        analyticsConsent.observe { consent in
            if consent != .granted { Task { await coStore.clear() } }
        }
        let analyticsBuffer = AnalyticsEventBuffer(
            directory: directory.appendingPathComponent("analytics", isDirectory: true))
        if analyticsConsent.isCollecting {
            _ = analyticsBuffer.appAttestKeys.record(for: analyticsBuffer.installID)
        } else {
            analyticsBuffer.appAttestKeys.discard()
        }
        let analytics = AnalyticsRecorder(
            consent: analyticsConsent, buffer: analyticsBuffer, works: wk,
            source: { resolvedRegistry.source(id: $0) }, defaults: defaults)
        let analyticsUploader = analyticsTransport.map { transport in
            let appAttest = (transport as? any AppAttestTransport).map {
                AppAttestClient(service: DeviceCheckAppAttestService(), transport: $0, keys: analyticsBuffer.appAttestKeys)
            }
            return AnalyticsUploader(buffer: analyticsBuffer, consent: analyticsConsent, transport: transport,
                                     defaults: defaults, appAttest: appAttest,
                                     bufferChanged: { [weak analytics] in analytics?.reloadFromBuffer() })
        }
        analytics.deletionQueued = { [weak analyticsUploader] in
            Task { await analyticsUploader?.sendPendingDeletes() }
        }

        // One limiter, passed explicitly rather than left to `MetadataUpgradeQueue`'s
        // default argument. ADR-0011 amends ADR-0007's "one owner of the client" to **one
        // owner of the rate limiter**, and that claim is only true by construction if
        // every AniList caller is handed the same instance. The queue and the pool draw on
        // the same 30/min budget.
        let anilist = injectedAniList ?? AniListAPI()
        let limiter = AniListRateLimiter()

        // Built before `HistoryStore` because the history store takes the completion sink
        // at construction.
        let mal = Self.makeMAL(directory: directory, defaults: defaults, works: wk,
                               credentials: malCredentials, preferences: malPreferences)
        let malProgress = mal.progress
        let (aniListAccount, aniListProgress) = Self.makeAniList(directory: directory, defaults: defaults,
                                                                 works: wk, limiter: limiter, credentials: aniListCredentials)

        // The completion sink. Synchronous and network-free by contract — it writes the
        // completed chapter to the outbox and returns.
        let hist = HistoryStore(defaults: defaults, works: wk, marksDirectory: directory,
                                authoritativeLocalChapter: { chapterID in
                                    localLibraryStore.authoritativeChapterSnapshot.contains(chapterID)
                                },
                                chapterCompleted: { [weak malProgress, weak aniListProgress, weak analytics] completion in
                                    malProgress?.chapterCompleted(completion)
                                    aniListProgress?.chapterCompleted(completion)
                                    analytics?.chapterCompleted(completion)
                                })
        let ts = TasteProfileStore(defaults: defaults)

        // One update state owner and one refresh pipeline for pull-to-refresh, activation,
        // and background delivery. Keeping the graph here makes accidental private stores
        // in any of those entry points visible to AppCompositionTests.
        let updateState = UpdateStateStore(directory: directory, works: wk)
        let refreshCoordinator = LibraryRefreshCoordinator(
            works: wk, library: lib, history: hist, updates: updateState, registry: resolvedRegistry)
        lib.configureRefreshCoordinator(refreshCoordinator)
        let fulfillmentParts = Self.makeFulfillment(works: wk, registry: resolvedRegistry,
                                                     defaults: defaults, countDirectory: listingCountDirectory)
        let composedFulfillment = fulfillmentParts.2
        let resolvedNotifications = notifications ?? UNUserNotificationCenterAdapter()
        let navigator = WorkNavigator()
        let updateNotifier = UpdateNotifier(notifications: resolvedNotifications,
                                            updates: updateState, works: wk, library: lib,
                                            registry: resolvedRegistry,
                                            defaults: defaults,
                                            openWork: { navigator.open($0) })
        // ADR-0021: the first save explains notifications before the system asks (#356).
        let notificationPrompt = NotificationAuthorizationPrompt(notifier: updateNotifier)
        lib.configureLibraryBecameNonEmpty { [weak notificationPrompt] in
            notificationPrompt?.libraryBecameNonEmpty()
        }
        // ADR-0021: removing a Work from the Library deletes its notification state, so
        // re-adding it establishes a fresh baseline (#342).
        lib.configureWorkLeftLibrary { [weak updateNotifier, weak analytics, weak lib] in
            updateNotifier?.forget(workId: $0)
            // Undoing an import is not the reader removing titles one by one (ADR-0036).
            if lib?.isImporting != true { analytics?.workUnsaved(workID: $0) }
        }
        lib.configureWorkSaved { [weak analytics] manga, workID in
            analytics?.workSaved(manga: manga, workID: workID)
        }
        let actionHandler = NotificationActionHandler(works: wk, history: hist, updates: updateState,
                                                       library: lib, fulfillment: composedFulfillment,
                                                       registry: resolvedRegistry,
                                                       notifications: resolvedNotifications)
        let notificationDelegate = UpdateNotificationDelegate(handleResponse: { [weak updateNotifier] in
            updateNotifier?.handleResponse(userInfo: $0)
        }, handleAction: { action, info, completion in
            actionHandler.handle(actionIdentifier: action, userInfo: info, completion: completion)
        })
        let repositoryUpdates = RepositoryUpdateHandle()
        let updateScheduler = UpdateScheduler(
            coordinator: refreshCoordinator,
            notifier: updateNotifier,
            refreshRepositories: { deadline in await repositoryUpdates.coordinator?.run(deadline: deadline) },
            flushStores: {
                updateState.flush()
                wk.flush()
            })

        // Hoisted for the same reason as the limiter directly above, and it is the same
        // claim: the queue would otherwise build its own via `memory ?? UpgradeAttemptMemory()`
        // and hold it privately, so "one owner of the attempt records" would be false by
        // construction. Two consumers now read it — the drain, deciding what to skip, and the
        // rail, deciding whether to explain itself (ADR-0015) — and if they saw different
        // records the notice would contradict the drain.
        let memory = UpgradeAttemptMemory(directory: directory)
        let localMatches = LocalMatchStore(directory: directory)
        // `resolver: nil` leaves `MetadataUpgradeQueue` to build its own, as it always has.
        // A `VerificationSwitches` override sat here from 2026-08-11 to 2026-08-13 to
        // instrument the ADR-0019 runs; it was `#if DEBUG` and nil unless an environment
        // variable was set, and it is gone now that both runs are written up.
        // The metadata → progress edge. The queue gains no progress dependency: it announces
        // a Work whose external ids it just learned, and the coordinator decides what that
        // is worth (Task 9 of the MAL plan).
        let upgrades = MetadataUpgradeQueue(works: wk, anilist: anilist, rateLimiter: limiter,
                                            resolver: resolvedMALResolver, memory: memory,
                                            workMetadataChanged: { [weak malProgress, weak aniListProgress] id in
                                                malProgress?.workMetadataChanged(id)
                                                aniListProgress?.workMetadataChanged(id)
                                             }, listingParticipates: { [resolvedRegistry] key in
                                                 resolvedRegistry.permitsExternalMatching(sourceID: key.sourceId)
                                             }, metadataEligibility: { [resolvedRegistry, localMatches] work in
                                                 MetadataUpgradeQueue.metadataEligibility(for: work, matches: localMatches) { key in
                                                     resolvedRegistry.permitsExternalMatching(sourceID: key.sourceId)
                                                 }
                                             }, matchingEvidence: { [resolvedRegistry] work in
                                                 try await MetadataUpgradeQueue.matchingEvidence(for: work, listingParticipates: {
                                                     resolvedRegistry.permitsExternalMatching(sourceID: $0.sourceId)
                                                 }, listing: { key in
                                                     try await resolvedRegistry.source(id: key.sourceId)?.manga(id: key.mangaId)
                                                 })
                                             })
        let localMatching = LocalMatchingCoordinator(
            works: wk, matches: localMatches, progress: malProgress, aniListProgress: aniListProgress,
            sourceAvailable: { [resolvedRegistry] sourceID in
                resolvedRegistry.source(id: sourceID) != nil
            },
            // confirm() itself notifies MALProgressCoordinator after writing the record.
            // No other component subscribes to this callback today.
            metadataChanged: { _ in },
            requestMetadata: { [weak upgrades] id in upgrades?.request(workID: id) })

        let localDetailsStore = LocalDetailsStore(directory: directory)
        // Its own resolver: this one may ask MyAnimeList only, never an installed Source, because
        // that is all the reader is told when they turn it on.
        let nameSearch = malResolver ?? MALEntityResolver(store: entityResolutionStore ?? .shared,
                                                          bridgeSearch: MALEntityResolver.noBridge, source: { nil })
        let localDetails = LocalDetailsCoordinator(
            defaults: defaults, details: localDetailsStore, library: lib, works: wk, matches: localMatches,
            local: localLibraryStore, search: { try await nameSearch.candidates(for: $0) }, fetch: malDetailFetch)

        let vocab = TagVocabularyStore(fetch: { try await limiter.run { try await anilist.tagVocabulary() } })
        let pool = AniListPoolStore()
        let coFetching = analyticsTransport as? any CoOccurrenceFetching
        let malDetailStore = malDetailStore ?? MALDetailStore()
        let malSourceChoiceStore = malSourceChoiceStore ?? MALSourceChoiceStore()

        // The engine pushes, the queue never pulls: pulling would mean the queue
        // building a profile, and building one mints Works (ADR-0009).
        let rec = RecommendationEngine(
            history: hist, library: lib, profileStore: ts, workStore: wk,
            source: { resolvedRegistry.externalIdSource },
            // The third pool (ADR-0011 slice 4). `makeProvider` runs on every rail build, so
            // the provider *struct* is rebuilt each time — that is fine and deliberate, it is
            // a few closures over two actor references. Only the actors need identity, and
            // they are captured from above.
            makeProvider: { @MainActor source in
                // One reverse resolver for both consumers, so the cache-write discipline
                // has a single implementation (ADR-0011). It needs no identity of its own —
                // all its durable state is in `EntityResolutionStore.shared` — so unlike
                // the two actors above, rebuilding it per rail build would also be correct.
                let reverse = MALReverseResolver(store: entityResolutionStore ?? .shared,
                                                 source: { resolvedRegistry.externalIdSource })
                return CompositeCandidateProvider(
                    tag: TagCandidateProvider(source: source),
                    mal: MALCandidateProvider(similar: MoreLikeThisProvider(
                        store: entityResolutionStore ?? .shared,
                        reverse: reverse, detailStore: malDetailStore,
                        fetchDetail: malDetailFetch,
                        permitsTitleSearch: { resolvedRegistry.permitsExternalMatching(sourceID: $0) },
                        source: { resolvedRegistry.externalIdSource })),
                    ani: AniListCandidateProvider(
                        // Hops to the `@MainActor` `WorkStore`; the provider deliberately
                        // is not main-actor-isolated. Same one-way shape as `PriorityPush`.
                        loadWorks: { await MainActor.run { wk.allWorkIds().compactMap { wk.work($0) } } },
                        vocabularyStore: vocab,
                        poolStore: pool,
                        query: { pair, limit in
                            try await limiter.run {
                                try await anilist.media(tags: [pair.a, pair.b], limit: limit)
                            }
                        },
                        resolve: { works in
                            await reverse.resolve(works: works, limit: poolResolveLimit)
                        }),
                    co: coFetching.map { transport in
                        CoOccurrenceCandidateProvider(
                            isEnabled: { await MainActor.run { analyticsConsent.isCollecting } },
                            fetchTable: { await transport.fetchCoOccurrenceTable() },
                            loadWorks: { await MainActor.run { wk.allWorkIds().compactMap { wk.work($0) } } },
                            titles: { ids in
                                try await limiter.run { try await anilist.media(malIds: ids, limit: ids.count) }
                            },
                            resolve: { works in await reverse.resolve(works: works, limit: works.count) },
                            store: coStore)
                    } ?? EmptyCandidateProvider())
            },
            pushPriority: { upgrades.setPriority($0) },
            // The one read-only question the recommender may ask the queue's memory
            // (ADR-0015). It cannot start, stop, or steer the drain — `suppresses` only
            // answers "does an unexpired failure already rule this Work out", which is what
            // separates "not tagged yet" from "cannot be tagged". Passed the whole `Work`
            // rather than an id so the `.unmatched(knownTitlesCount:)` comparison stays
            // paired with the Work it was recorded for.
            tagBlocked: { memory.suppresses($0) },
            admits: { resolvedRegistry.admitsForDiscovery($0) },
            suggestedMALID: { [weak localDetails] in localDetails?.suggestedMALID(for: $0) })
        rec.feedbackRecorded = { [weak analytics] kind, manga in
            analytics?.recommendationFeedback(kind, manga: manga)
        }

        self.localFolderBookmarks = LocalFolderBookmarkStore(directory: directory)
        self.works = wk
        self.analyticsConsent = analyticsConsent
        self.analytics = analytics
        self.analyticsUploader = analyticsUploader
        self.coOccurrenceStore = coStore
        self.coOccurrenceEnabled = coFetching != nil
        self.library = lib
        self.history = hist
        self.taste = ts
        self.attempts = memory
        self.queue = upgrades
        self.localMatching = localMatching
        self.malEntityResolver = resolvedMALResolver
        self.localMatchStore = localMatches
        self.localDetailsStore = localDetailsStore
        self.localDetails = localDetails
        self.updates = updateState
        self.refresh = refreshCoordinator
        self.notifier = updateNotifier
        self.notificationPrompt = notificationPrompt
        self.workNavigator = navigator
        self.notificationDelegate = notificationDelegate
        self.notificationActions = actionHandler
        self.scheduler = updateScheduler
        self.engine = rec
        self.vocabularyStore = vocab
        self.poolStore = pool
        self.account = mal.account
        self.malProgress = malProgress
        self.malOutbox = mal.outbox
        self.aniListAccount = aniListAccount
        self.aniListProgress = aniListProgress
        self.registry = resolvedRegistry
        self.hostRateLimiters = HostRateLimiterRegistry()
        self.imageLoadReporter = ImageLoadReporter(rateLimiters: self.hostRateLimiters)
        let serverStore = ServerStore(directory: ServerStore.directory(in: directory))
        let serverCredentials = serverCredentials ?? ServerCredentialStore(dataStore: ServerKeychainDataStore(),
            markerStore: MALUserDefaultsInstallationMarkerStore(defaults: defaults, key: "server.installation-marker"))
        let serverState = ServerConnectionState()
        self.serverSettings = ServerSettingsViewModel(store: serverStore, credentials: serverCredentials,
            registry: resolvedRegistry, connectionState: serverState,
            makeTransport: serverTransport ?? { ServerDraftTransport(record: $0, credential: $1) },
            savedTransport: serverSavedTransport)
        let serverAuthorization = serverImageAuthorizer ?? ServerImageAuthorization(
            store: serverStore, credentials: serverCredentials,
            stateChanged: { await serverState.update($0, state: .needsSignIn) })
        self.imageCache = injectedImageCache ?? ImageCache(serverAuthorizer: serverAuthorization,
                                                         serverSessionFetcher: serverImageFetcher,
                                                         reporter: self.imageLoadReporter)
        // An injected storage root isolates every unit/UI fixture from the real group.
        let isUnitTestHost = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil
        let widgetRoot = WidgetDirectory.select(directory: directory,
            locations: (WorkStore.applicationSupportDirectory(), WidgetSnapshotPublisher.groupDirectory(),
                        FileManager.default.temporaryDirectory),
            arguments: ProcessInfo.processInfo.arguments, unitTestHost: isUnitTestHost,
            injected: widgetDirectory)
        self.coverChoices = CoverChoiceStore(defaults: defaults, works: wk, registry: resolvedRegistry,
                                             details: localDetailsStore)
        let publisher = WidgetSnapshotPublisher(
            builder: WidgetSnapshotBuilder(works: wk, library: lib, history: hist, updates: updateState,
                                           registry: resolvedRegistry, coverChoices: self.coverChoices,
                                           defaults: defaults),
            directory: widgetRoot, cache: self.imageCache, reloader: WidgetCenterReloader())
        self.widgetSnapshots = publisher
        refreshCoordinator.didFinishRun = { [weak publisher] in publisher?.publish(budget: $0) }
        self.malDetailStore = malDetailStore
        self.malSourceChoiceStore = malSourceChoiceStore
        self.malDetailFetch = malDetailFetch
        self.aniListReceptions = AniListReceptionCache(fetch: aniListReception ?? { id in
            try await limiter.run { try await anilist.reception(malId: id) }
        })
        self.entityResolutionStore = entityResolutionStore ?? .shared
        (self.listingCounts, self.sourcePreferences, self.fulfillment) = fulfillmentParts
        self.workSources = Self.makeWorkSources(works: wk, preferences: self.sourcePreferences,
                                                fulfillment: self.fulfillment, library: lib,
                                                malChoices: malSourceChoiceStore, updates: updateState)
        self.readingModes = ReadingModeStore(defaults: defaults, works: wk)
        self.downloads = DownloadCenter(files: DownloadFiles(root: directory.appendingPathComponent("Downloads", isDirectory: true)),
                                        registry: self.registry, imageCache: self.imageCache, defaults: defaults,
                                        monitor: downloadMonitor ?? DownloadNetworkMonitor(),
                                        backgroundRun: DownloadBackgroundRun.system())
        self.readMALList = mal.readList
        self.libraryImporter = LibraryImporter(
            library: lib, works: wk, history: hist, updates: updateState, registry: resolvedRegistry,
            counts: self.listingCounts, directory: directory,
            isCustomized: { [coverChoices, sourcePreferences, downloads] work, listing in
                work.map { coverChoices.activeChoice(for: $0) != nil || sourcePreferences.choice(for: $0) != nil } ?? false
                    || !downloads.savedChapters(of: listing).isEmpty
            })
        let extensionResult = Self.makeExtensions(directory: directory,
                                                   defaults: defaults,
                                                   transport: repositoryTransport,
                                                   registry: self.registry,
                                                   rateLimiters: self.hostRateLimiters)
        self.extensions = extensionResult.composition
        repositoryUpdates.coordinator = self.extensions?.updates
        self.extensions?.installer.installed = { [weak analytics] adult in
            analytics?.sourceInstalled(adult)
        }
        let history = self.history, works = self.works, updates = self.updates
        self.backup = LibraryBackupController(service: backupService, outcome: restoreOutcome) {
            works.flush(); updates.flush(); history.flush()
        }
        self.extensionStorageError = extensionResult.error ?? identityMigrationError
    }

    // swiftlint:enable function_body_length

    /// Both identity migrations, before anything reads a Source id. Only the installed-Source
    /// migration can fail; its message is returned for `extensionStorageError`.
    private static func runIdentityMigrations(directory: URL, defaults: UserDefaults) -> String? {
        WeebCentralIdentityMigration.run(directory: directory, defaults: defaults)
        do {
            try InstalledSourceIDMigration.run(directory: directory, defaults: defaults)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private struct MALGraph {
        let outbox: MALProgressOutbox
        let account: MALAccountStore
        let progress: MALProgressCoordinator
        let readList: () async throws -> MALList
    }

    /// The MyAnimeList stack. Nothing here touches the network until the user signs in: the
    /// account restores from what is already on disk, and the drain only runs once `start()`
    /// is called with a signed-in account.
    private static func makeMAL(
        directory: URL,
        defaults: UserDefaults,
        works wk: WorkStore,
        credentials malCredentials: MALCredentialStore?,
        preferences malPreferences: MALAccountPreferenceStore?
    ) -> MALGraph {
        let outbox = MALProgressOutbox(directory: directory)
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uitest-mal-reset-outbox") {
            // Task 12's stand-in-account checks share the seeded app container. Isolate each
            // initial launch without risking another account's durable queued work.
            try? outbox.clear(userID: Self.malUITestProfile.id)
        }
#endif
        let malConfiguration = MALOAuthConfiguration(
            clientID: (Bundle.main.object(forInfoDictionaryKey: "MALClientID") as? String) ?? "",
            redirectURI: Self.malRedirectURI)
        let malTransport = MALURLSessionTransport()
        let credentials = malCredentials ?? MALCredentialStore(
            dataStore: MALKeychainCredentialDataStore(),
            markerStore: MALUserDefaultsInstallationMarkerStore(defaults: defaults))
        let tokenClient = MALTokenClient(configuration: malConfiguration, transport: malTransport)
        // The refresh spinner in Settings, through the same weak-box shape as `drain` below
        // and for the same reason: the token manager is built before the account store.
        let refreshHandle = MALRefreshHandle()
        let tokens = MALTokenManager(client: tokenClient, store: credentials) { isRefreshing in
            Task { @MainActor in
                guard let account = refreshHandle.account else { return }
                if isRefreshing { account.refreshBegan() } else { account.refreshEnded() }
            }
        }
#if DEBUG
        if MALDebugTokenExport.isRequested() {
            Task { await MALDebugTokenExport.export(token: { try await tokens.accessToken() },
                                                    to: MALDebugTokenExport.fileURL) }
        }
#endif
        // The verb is the client's verified default now — see `MALListUpdateVerb`.
        // Only this client takes the simulated outage; `tokenClient` above keeps the real
        // transport so a `-uitest-mal-offline` run cannot disturb a real account's credentials.
        var progressTransport: any MALHTTPTransport = malTransport
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uitest-mal-offline") {
            progressTransport = MALOfflineTransport()
        }
#endif
        let malClient = MALAuthenticatedClient(tokens: tokens, transport: progressTransport)
        // **Retry now** has to reach a coordinator that does not exist yet, and the
        // coordinator needs the account store — so the button goes through a box that is
        // filled in a few lines below. Weak, so the graph holds no cycle.
        let drain = MALDrainHandle()
        let accountStore = MALAccountStore(
            configuration: malConfiguration,
            presenter: MALWebAuthPresenter(),
            tokenClient: tokenClient,
            credentials: credentials,
            preferences: malPreferences
                ?? MALUserDefaultsAccountPreferenceStore(defaults: defaults),
            outbox: outbox,
            // The identity read for a token that is not in the manager yet — see
            // `MALAuthenticatedClient.currentUser(accessToken:transport:)`.
            fetchIdentity: { token in
                try await MALAuthenticatedClient.currentUser(accessToken: token,
                                                             transport: malTransport)
            },
            invalidateTokenCache: { await tokens.invalidate() },
            retryDelivery: { drain.coordinator?.retryNow() })
        let malProgress = MALProgressCoordinator(
            outbox: outbox,
            client: malClient,
            account: accountStore,
            // The coordinator never resolves anything itself; it only reads what the Work
            // already knows, and waits for the queue's signal otherwise.
            malID: { wk.work($0)?.externalIds.mal },
            // Deferred progress is keyed by the Work id at completion time; a merge since
            // then leaves that id resolving to its survivor only through the aliases.
            canonicalWorkID: { wk.work($0)?.id })
        drain.coordinator = malProgress
        refreshHandle.account = accountStore
        let listClient = MALAuthenticatedClient(tokens: tokens, transport: MALListTransport())
        let readList: () async throws -> MALList = { [weak accountStore] in
            do {
                return try await MALListReader { try await listClient.mangaList(offset: $0, limit: $1) }.read()
            } catch MALRequestFailure.reauthorizationRequired {
                await accountStore?.reauthorizationRequired()
                throw MALRequestFailure.reauthorizationRequired
            }
        }
        return MALGraph(outbox: outbox, account: accountStore, progress: malProgress, readList: readList)
    }

    /// AniList's half of progress sync (ADR-0033): the same queue and rules as MyAnimeList's,
    /// under its own file, account and ids.
    private static func makeAniList(directory: URL, defaults: UserDefaults, works: WorkStore,
                                    limiter: AniListRateLimiter,
                                    credentials injected: AniListCredentialStore?) -> (AniListAccountStore, MALProgressCoordinator) {
        let outbox = MALProgressOutbox(directory: directory, name: "anilist-progress-outbox")
        // An ephemeral session: these answers are about one reader and stay out of the shared cache.
        let session = URLSession(configuration: .ephemeral)
        let transport: AniListAPI.Transport = { request in
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw AniListError.invalidResponse }
            return (data, http)
        }
        let drain = MALDrainHandle()
        var clientID = (Bundle.main.object(forInfoDictionaryKey: "AniListClientID") as? String) ?? ""
        var credentials = injected ?? AniListCredentialStore(
            data: MALKeychainCredentialDataStore(account: "anilist.credential"),
            marker: MALUserDefaultsInstallationMarkerStore(defaults: defaults, key: "anilist.installation-marker"))
#if DEBUG
        // A test's account must work in a build without a client ID, such as CI's.
        if injected != nil { clientID = "0" }
        // A made-up account in memory. Its token is refused by AniList, so nothing can be sent.
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-uitest-anilist") {
            clientID = "0"
            credentials = AniListCredentialStore(data: MALInMemoryCredentialDataStore(),
                                                 marker: MALInMemoryInstallationMarkerStore())
            if !arguments.contains("-uitest-anilist-signed-out") {
                let expired = arguments.contains("-uitest-anilist-expired")
                try? credentials.save(AniListCredential(
                    token: "fixture", expiresAt: expired ? .distantPast : .distantFuture,
                    user: MALUserIdentity(id: 0, name: "Fixture Reader", pictureURL: nil)))
            }
        }
#endif
        let account = AniListAccountStore(
            clientID: clientID,
            presenter: MALWebAuthPresenter(),
            credentials: credentials,
            defaults: defaults, outbox: outbox,
            fetchUser: { try await AniListProgressClient.user(token: $0, transport: transport) },
            retryDelivery: { drain.coordinator?.retryNow() })
        let progress = MALProgressCoordinator(
            outbox: outbox,
            client: AniListProgressClient(token: { [weak account] in await account?.token },
                                          transport: transport, limiter: limiter),
            account: account,
            malID: { works.work($0)?.externalIds.anilist },
            // The id a Source sends with a title is MyAnimeList's.
            listedID: { _ in nil },
            canonicalWorkID: { works.work($0)?.id })
        drain.coordinator = progress
        return (account, progress)
    }

    /// The installed-Source subsystem (Phase 4). Restores every installed Source from
    /// its stored declaration at launch — re-validated, per ADR-0003 Amendment 4 — and
    /// mirrors the result into `registry`, the graph's one. Nothing here touches the
    /// network: the transport is used only by add, refresh, install and update, none of
    /// which run at launch.
    private static func makeExtensions(
        directory: URL,
        defaults: UserDefaults,
        transport: (any RepositoryTransport)?,
        registry: SourceRegistry,
        rateLimiters: HostRateLimiterRegistry
    ) -> (composition: ExtensionComposition?, error: String?) {
        let host: ExtensionHostCapabilityFactory
        do {
            host = try ExtensionHostCapabilityFactory(directory: directory, rateLimiters: rateLimiters)
        } catch {
            return (nil, "Installed Sources could not be read. Nothing was removed.")
        }
        let repositories = RepositoryStore(directory: directory)
        repositories.cleanupScripts()
        let lifecycle = SourceLifecycleRegistry()
        let acknowledgement = AdultInstallAcknowledgementHandle()
        let trust = RepositoryTrustHandle()
        let installer = ExtensionInstaller(
            store: repositories,
            registry: lifecycle,
            transport: transport ?? URLSessionRepositoryTransport(supportedFormats: [1, 2]),
            dataEraser: InstalledSourceDataEraser(storage: host.storageRepository),
            acknowledgeAdult: { await acknowledgement.acknowledge($0) },
            confirmTrust: { await trust.confirm($0) })
        installer.restoreInstalledSources()
        let registrar = ExtensionSourceRegistrar(store: repositories, lifecycle: lifecycle,
                                                 host: host, registry: registry)
        let composition = ExtensionComposition(repositories: repositories, installer: installer,
                                               host: host, registrar: registrar,
                                               adultAcknowledgement: acknowledgement,
                                               repositoryTrust: trust,
                                               migrationDirectory: directory,
                                               migrationDefaults: defaults,
                                               updates: RepositoryUpdateCoordinator(installer: installer,
                                                   isEnabled: { RepositoryUpdateCoordinator.isEnabled(in: defaults) }))
        // Before any view reads the registry, so the withdrawn package is never browsable.
        return (composition, composition.retireBundledSources())
    }

    /// Fulfillment's three pieces (ADR-0004). Extracted from `init` only because it had
    /// grown past the body-length limit; the wiring itself is ordinary.
    ///
    /// The count cache takes no `directory`: chapter counts are disposable and belong in
    /// `Caches/` rather than beside the authoritative stores, so it keeps its own default.
    private static func makeFulfillment(
        works: WorkStore,
        registry: SourceRegistry,
        defaults: UserDefaults,
        countDirectory: URL?
    ) -> (ListingCountCache, SourcePreferenceStore, FulfillmentCoordinator) {
        // `nil` is the real Caches directory. A hermetic UI fixture passes its own, or counts
        // recorded by one run (a 24-hour cache) answer the next run's fixture.
        let counts = countDirectory.map { ListingCountCache(directory: $0) } ?? ListingCountCache()
        let preferences = SourcePreferenceStore(defaults: defaults, works: works)
        return (counts, preferences,
                FulfillmentCoordinator(works: works, registry: registry,
                                       counts: counts, preferences: preferences))
    }

    // swiftlint:disable function_parameter_count
    private static func makeWorkSources(works: WorkStore, preferences: SourcePreferenceStore,
                                        fulfillment: FulfillmentCoordinator, library: LibraryStore,
                                        malChoices: MALSourceChoiceStore,
                                        updates: UpdateStateStore) -> WorkSourcesCoordinator {
        WorkSourcesCoordinator(works: works, preferences: preferences, fulfillment: fulfillment,
                               library: library, malChoices: malChoices, updates: updates)
    }
    // swiftlint:enable function_parameter_count
}

/// The one indirection in this file: `MALAccountStore`'s **Retry now** needs the
/// coordinator, and the coordinator needs the account store. Weak on purpose — the
/// composition owns the coordinator, and this must not be a second owner.
@MainActor
final class MALDrainHandle {
    weak var coordinator: MALProgressCoordinator?
}

/// The same indirection for the other direction of the same cycle: `MALTokenManager` is
/// built before the account store it notifies about a refresh in flight. Weak for the same
/// reason — the composition owns the store.
final class MALRefreshHandle: @unchecked Sendable {
    @MainActor weak var account: MALAccountStore?
}

/// The acknowledgement before every install (repository format design §7.1, ADR-0003
/// Amendment 18) is a sheet in Settings. Until it is wired here, every
/// install is **declined** and nothing is persisted — the fail-closed answer ADR-0003
/// Amendment 2 requires of the classification — rather than waved through.
@MainActor
final class AdultInstallAcknowledgementHandle {
    var present: ((AdultInstallAcknowledgement) async -> Bool)?

    func acknowledge(_ acknowledgement: AdultInstallAcknowledgement) async -> Bool {
        await present?(acknowledgement) ?? false
    }
}

@MainActor
final class RepositoryTrustHandle {
    var present: ((RepositoryTrustRequest) async -> Bool)?

    func confirm(_ request: RepositoryTrustRequest) async -> Bool {
        await present?(request) ?? false
    }
}
