//
//  EtokiApp.swift
//  Etoki
//
//  Created by Elias Magdaleno on 5/31/24.
//

import SwiftUI
import UserNotifications
import os

@main
struct EtokiApp: App {
    @UIApplicationDelegateAdaptor(ReaderRotationLock.self) private var rotationLock

    // Persisted appearance choice; drives the whole app's color scheme.
    @AppStorage(appearanceStorageKey) private var appearanceRaw = AppearanceMode.system.rawValue

    @Environment(\.scenePhase) private var scenePhase

    // App-wide stores + the recommendation engine, all owned here so the engine shares
    // the exact same store instances the rest of the app writes to.
    @StateObject private var library: LibraryStore
    @StateObject private var appLock = EtokiApp.makeAppLock()
    @StateObject private var history: HistoryStore
    @StateObject private var taste: TasteProfileStore
    @StateObject private var works: WorkStore
    @StateObject private var engine: RecommendationEngine
    /// Owned here so it lives as long as the app and shares the one `WorkStore`, but
    /// deliberately **not** put in the environment: it publishes nothing, so a view that
    /// could reach it could only misuse it (ADR-0010).
    @StateObject private var queue: MetadataUpgradeQueue
    @StateObject private var updates: UpdateStateStore
    /// Observable, and injected into the environment for the Settings account section.
    @StateObject private var account: MALAccountStore
    @StateObject private var aniListAccount: AniListAccountStore
    /// Fulfillment (ADR-0004). Both are observable and both are written from the UI —
    /// Settings sets the primary source, the detail page pins a Listing — so both belong
    /// in the environment rather than staying inside the composition.
    @StateObject private var sourcePreferences: SourcePreferenceStore
    @StateObject private var readingModes: ReadingModeStore
    @StateObject private var coverChoices: CoverChoiceStore
    @StateObject private var fulfillment: FulfillmentCoordinator
    @StateObject private var workSources: WorkSourcesCoordinator
    @StateObject private var analyticsConsent: AnalyticsConsentStore
    @StateObject private var analytics: AnalyticsRecorder
    /// The graph's registry, so views resolve sources from the same one the services do.
    @StateObject private var registry: SourceRegistry
    @StateObject private var serverSettings: ServerSettingsViewModel
    @StateObject private var localImporter: LocalImportViewModel
    @StateObject private var localFolders: LocalFolderCoordinator
    /// Where a tapped new-chapter notification lands; the Library tab observes it.
    @StateObject private var workNavigator: WorkNavigator
    @StateObject private var notificationPrompt: NotificationAuthorizationPrompt

    /// Plain properties rather than `@StateObject` — neither publishes anything, so a view
    /// that could reach one could only misuse it (ADR-0010). See `AppComposition` for why
    /// they are held for the app's lifetime rather than built per rail build.
    private let vocabularyStore: TagVocabularyStore
    private let poolStore: AniListPoolStore
    /// Same reason as the two above: the coordinator publishes nothing. It is held for the
    /// app's lifetime because the drain is its own serial task, and a rebuilt coordinator
    /// would be a second one.
    private let malProgress: MALProgressCoordinator
    private let aniListProgress: MALProgressCoordinator
    private let localMatching: LocalMatchingCoordinator
    private let malEntityResolver: MALEntityResolver
    private let localMatchStore: LocalMatchStore
    @StateObject private var localDetailsStore: LocalDetailsStore
    @StateObject private var localDetails: LocalDetailsCoordinator
    private let analyticsUploader: AnalyticsUploader?
    private let refresh: LibraryRefreshCoordinator
    private let notifier: UpdateNotifier
    private let scheduler: UpdateScheduler
    /// Held because `UNUserNotificationCenter.delegate` is weak.
    private let notificationDelegate: UpdateNotificationDelegate
    /// Installed Sources (Phase 4). Held for the app's lifetime so the registrar keeps
    /// `registry` current; views reach the sources through `registry`, never this.
    private let extensions: AppComposition.ExtensionComposition?
    private let extensionStorageError: String?
    private let widgetSnapshots: WidgetSnapshotPublisher
    private let imageCache: ImageCache
    @StateObject private var downloads: DownloadCenter
    @StateObject private var libraryImporter: LibraryImporter
    private let readMALList: () async throws -> MALList
#if DEBUG
    private let refererReaderFixture: ImageRefererUITestFixture.Storage?
#endif
    private let malDetailStore: MALDetailStore
    private let backup: LibraryBackupController
    private let malSourceChoiceStore: MALSourceChoiceStore
    private let malDetailFetch: @Sendable (Int) async throws -> MyAnimeListMangaDetail
    private let entityResolutionStore: EntityResolutionStore
    private let listingCountCache: ListingCountCache
    private let analyticsRegion: String?

    // swiftlint:disable function_body_length cyclomatic_complexity
    /// The graph itself lives in `AppComposition`, where it can be built against temp
    /// storage and asserted on. This initializer does nothing but adopt what it built.
    init() {
        InkNavigationTitles.install()
        // A UI test asserting the signed-out MyAnimeList section must not read this
        // device's real account, or it passes on fresh CI and fails on any machine that
        // has signed in. `#if DEBUG` so no release build can be talked out of its account.
        var ephemeralCredentials: MALCredentialStore?
        var ephemeralPreferences: MALAccountPreferenceStore?
        var defaults = UserDefaults.standard
        var directory = WorkStore.applicationSupportDirectory()
        var updateRegistry: SourceRegistry?
        var repositoryTransport: (any RepositoryTransport)?
        var fixtureImageCache: ImageCache?
        var fixtureServerCredentials: ServerCredentialStore?
        var fixtureServerTransport: ServerSettingsViewModel.TransportFactory?
        var fixtureServerSavedTransport: (@Sendable (ServerRecord) -> any ServerTransport)?
        var fixtureServerImageFetcher: (any URLSessionDataFetching)?
        var fixtureDetailStore: MALDetailStore?
        var fixtureChoiceStore: MALSourceChoiceStore?
        var fixtureEntityStore: EntityResolutionStore?
        var fixtureMALResolver: MALEntityResolver?
        var fixtureLocalStore: LocalLibraryStore?
        var fixtureAniList: AniListAPI?
        var fixtureCountDirectory: URL?
        var fixtureDownloadMonitor: (any DownloadNetworkMonitoring)?
        var analyticsRegion: String?
        var fixtureDetailFetch: @Sendable (Int) async throws -> MyAnimeListMangaDetail = {
            try await MyAnimeListAPI.mangaDetail(id: $0)
        }
        analyticsRegion = nil
#if DEBUG
        let refererFixture: ImageRefererUITestFixture.Storage?
        if ImageRefererUITestFixture.isRequested {
            do { refererFixture = try ImageRefererUITestFixture.storage() } catch {
                preconditionFailure("Invalid hermetic reader fixture: \(error)")
            }
        } else { refererFixture = nil }
        self.refererReaderFixture = refererFixture
        if ServerSourceUITestFixture.isRequested {
            do {
                let storage = try ServerSourceUITestFixture.storage()
                defaults = storage.defaults; directory = storage.directory; updateRegistry = storage.registry
                fixtureServerCredentials = storage.credentials
                let transport = storage.transport
                fixtureServerTransport = { _, _ in transport }
                fixtureServerSavedTransport = { _ in transport }
                fixtureServerImageFetcher = transport
                fixtureAniList = AniListAPI(transport: { _ in throw ServerError.unreachable })
                (ephemeralCredentials, ephemeralPreferences) = AppComposition.ephemeralMALAccount()
            } catch { preconditionFailure("Invalid hermetic server fixture") }
        } else if let refererFixture {
            defaults = refererFixture.defaults
            directory = refererFixture.directory
            updateRegistry = refererFixture.registry
            fixtureImageCache = refererFixture.cache
        } else if DownloadsUITestFixture.isRequested {
            let storage = DownloadsUITestFixture.storage()
            defaults = storage.defaults
            directory = storage.directory
            updateRegistry = storage.registry
            fixtureImageCache = storage.cache
            fixtureDownloadMonitor = storage.monitor
            (ephemeralCredentials, ephemeralPreferences) = AppComposition.ephemeralMALAccount()
        } else if LocalMatchingUITestFixture.isRequested {
            let storage = LocalMatchingUITestFixture.storage()
            defaults = storage.defaults
            directory = storage.directory
            fixtureMALResolver = storage.resolver
            fixtureLocalStore = storage.localStore
            fixtureAniList = storage.anilist
            fixtureDetailFetch = LocalMatchingUITestFixture.fetchDetail
            updateRegistry = LocalMatchingUITestFixture.registry(defaults: defaults, localStore: storage.localStore)
        } else if LibraryMigrateUITestFixture.isRequested {
            let storage = LibraryMigrateUITestFixture.storage()
            defaults = storage.defaults
            directory = storage.directory
            fixtureCountDirectory = storage.directory.appendingPathComponent("ListingCounts")
            updateRegistry = LibraryMigrateUITestFixture.registry(defaults: defaults)
            fixtureDetailFetch = { id in
                MyAnimeListMangaDetail(id: id, title: "Fixture title", synopsis: "", mainPicture: nil,
                                       genres: [], relatedManga: [], recommendations: [], nsfw: .white,
                                       alternativeTitles: .init(synonyms: [], en: nil, ja: nil))
            }
        } else if LibraryImportUITestFixture.isRequested {
            (defaults, directory) = LibraryImportUITestFixture.storage()
            updateRegistry = LibraryImportUITestFixture.registry(defaults: defaults)
            (ephemeralCredentials, ephemeralPreferences) = AppComposition.seededMALAccount(.signedIn)
        } else if let region = AnalyticsUITestFixture.region {
            let storage = AnalyticsUITestFixture.storage()
            defaults = storage.defaults
            directory = storage.directory
            analyticsRegion = region
        } else if let fixtureState = MALHubUITestFixture.state {
            let storage = MALHubUITestFixture.storage()
            defaults = storage.defaults
            directory = storage.directory
            fixtureDetailStore = storage.detailStore
            fixtureChoiceStore = storage.choiceStore
            fixtureEntityStore = storage.entityStore
            fixtureCountDirectory = storage.directory.appendingPathComponent("ListingCounts")
            fixtureDetailFetch = MALHubUITestFixture.fetchDetail
            updateRegistry = MALHubUITestFixture.registry(state: fixtureState, defaults: defaults)
        } else if TitleSourcesUITestFixture.isRequested {
            let storage = TitleSourcesUITestFixture.storage()
            defaults = storage.defaults
            directory = storage.directory
            fixtureEntityStore = storage.entityStore
            fixtureDetailFetch = TitleSourcesUITestFixture.fetchDetail
            fixtureCountDirectory = storage.directory.appendingPathComponent("ListingCounts")
            updateRegistry = TitleSourcesUITestFixture.registry(defaults: defaults)
        } else if ProcessInfo.processInfo.arguments.contains("-uitest-local-import") || LocalFolderUITestFixture.isRequested {
            let storageID = ProcessInfo.processInfo.environment["MANGACARTA_UI_TEST_STORAGE_ID"] ?? UUID().uuidString
            let suite = "local-import-ui-test-\(storageID)"
            defaults = UserDefaults(suiteName: suite)!
            defaults.removePersistentDomain(forName: suite)
            directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("MangaCarta-LocalImportUITest-\(storageID)", isDirectory: true)
            try? FileManager.default.removeItem(at: directory)
            let local = LocalLibraryStore(root: directory.appendingPathComponent("LocalLibrary"), pageYield: {
                if LocalFolderUITestFixture.isRequested && LocalFolderUITestFixture.state == "scanning" {
                    try? await Task.sleep(nanoseconds: 60_000_000_000)
                } else { await Task.yield() }
            })
            if LocalFolderUITestFixture.isRequested { try? LocalFolderUITestFixture.prepare(directory: directory) }
            updateRegistry = SourceRegistry(sources: [LocalSource(store: local)])
        } else if ProcessInfo.processInfo.arguments.contains("-uitest-mal-signed-out") {
            (ephemeralCredentials, ephemeralPreferences) = AppComposition.ephemeralMALAccount()
        } else if let state = Self.uiTestAccountState {
            // The other account states, on the same ephemeral stores and for the same
            // reason: a screenshot of "signed in" must not be of the real account.
            (ephemeralCredentials, ephemeralPreferences) = AppComposition.seededMALAccount(state)
        }
        if let updateState = UpdatesUITestFixture.state {
            let storage = UpdatesUITestFixture.freshStorage(for: updateState)
            defaults = storage.defaults
            directory = storage.directory
            // The picker only exists when two sources are registered, so this state is
            // the one that registers a second.
            updateRegistry = updateState == .twoListings
                ? SourceRegistry(sources: [UpdatesUITestSource(), UpdatesUITestAltSource()])
                : updateState == .notificationActions
                ? SourceRegistry(sources: [NotificationActionsUITestSource()])
                : updateState == .continueReading
                ? SourceRegistry(sources: [ContinueReadingUITestSource(), UpdatesScreenUITestSource(),
                                           FailingUpdatesUITestSource()])
                : updateState.usesUpdatesScreenSources
                ? SourceRegistry(sources: [UpdatesScreenUITestSource(), FailingUpdatesUITestSource()])
                : SourceRegistry(sources: [UpdatesUITestSource()])
        }
        if ProcessInfo.processInfo.arguments.contains("-uitest-zero-sources") {
            updateRegistry = SourceRegistry(sources: [])
        }
        if ProcessInfo.processInfo.arguments.contains("-uitest-repository-settings") {
            let suite = "repository-settings-ui-test"
            defaults = UserDefaults(suiteName: suite)!
            defaults.removePersistentDomain(forName: suite)
            UserDefaults.standard.removeObject(forKey: RepositorySettingsViewModel.declaredAgeKey)
            UserDefaults.standard.removeObject(forKey: RepositorySettingsViewModel.showAdultSourcesKey)
            directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("MangaCarta-RepositorySettingsUITest", isDirectory: true)
            try? FileManager.default.removeItem(at: directory)
            repositoryTransport = AppComposition.RepositorySettingsUITestTransport(
                includesPlainSource: ProcessInfo.processInfo.arguments.contains("-uitest-repository-plain"),
                includesReportingSource: ProcessInfo.processInfo.arguments.contains("-uitest-repository-reports"),
                includesRefererSource: ProcessInfo.processInfo.arguments.contains("-uitest-repository-referer"),
                includesLongRefererSource: ProcessInfo.processInfo.arguments.contains("-uitest-repository-referer-long"),
                includesSignedIndex: ProcessInfo.processInfo.arguments.contains("-uitest-repository-signed"))
        }
        if ProcessInfo.processInfo.arguments.contains("-uitest-repository-state") {
            repositoryTransport = RepositoryTrustUITestTransport()
            defaults.set(false, forKey: RepositoryUpdateCoordinator.settingsKey)
        }
        // Library's question about finding details fills a phone at the largest text size. Only the
        // tests about it want it there.
        let arguments = ProcessInfo.processInfo.arguments
        if !arguments.contains("-uitest-ask-find-details"),
           arguments.contains("-uitest-local-import") || LocalFolderUITestFixture.isRequested
            || LocalMatchingUITestFixture.isRequested {
            defaults.set(false, forKey: LocalDetailsCoordinator.settingKey)
        }
#endif
        let analyticsNoticeSuppressed = ProcessInfo.processInfo.arguments.contains {
            $0.hasPrefix("-uitest-")
        } && analyticsRegion == nil
        let composed = AppComposition(defaults: defaults, directory: directory,
                                      malCredentials: ephemeralCredentials,
                                      malPreferences: ephemeralPreferences,
                                      anilist: fixtureAniList,
                                      malResolver: fixtureMALResolver,
                                      entityResolutionStore: fixtureEntityStore,
                                      malDetailStore: fixtureDetailStore,
                                      malDetailFetch: fixtureDetailFetch,
                                      registry: updateRegistry,
                                      imageCache: fixtureImageCache,
                                      serverCredentials: fixtureServerCredentials,
                                      serverTransport: fixtureServerTransport,
                                      serverSavedTransport: fixtureServerSavedTransport,
                                      serverImageFetcher: fixtureServerImageFetcher,
                                      repositoryTransport: repositoryTransport,
                                      malSourceChoiceStore: fixtureChoiceStore,
                                      listingCountDirectory: fixtureCountDirectory,
                                      downloadMonitor: fixtureDownloadMonitor,
                                      analyticsNoticeSuppressed: analyticsNoticeSuppressed)
#if DEBUG
        if let transport = repositoryTransport as? RepositoryTrustUITestTransport,
           let extensions = composed.extensions,
           let index = ProcessInfo.processInfo.arguments.firstIndex(of: "-uitest-repository-state"),
           ProcessInfo.processInfo.arguments.indices.contains(index + 1) {
            let state = ProcessInfo.processInfo.arguments[index + 1]
            Task { await RepositoryTrustUITestFixture.seed(extensions, transport: transport, state: state) }
        }
        if let fixtureLocalStore, LocalMatchingUITestFixture.isRequested {
            LocalMatchingUITestFixture.seed(composed, localStore: fixtureLocalStore)
        }
        if MALHubUITestFixture.state != nil {
            MALHubUITestFixture.seed(composed)
        }
        if DownloadsUITestFixture.isRequested { DownloadsUITestFixture.seed(composed) }
        if LibraryMigrateUITestFixture.isRequested {
            LibraryMigrateUITestFixture.seed(composed)
        }
        if TitleSourcesUITestFixture.isRequested {
            TitleSourcesUITestFixture.seed(composed)
        }
        if let updateState = UpdatesUITestFixture.state {
            UpdatesUITestFixture.seed(updateState, in: composed)
        }
        if let url = LiveUITestRepositoryInstall.requestedURL, let extensions = composed.extensions {
            let registry = composed.registry
            Task { await LiveUITestRepositoryInstall.run(url: url, extensions: extensions, registry: registry) }
        }
#endif
        self.vocabularyStore = composed.vocabularyStore
        self.poolStore = composed.poolStore
        self.malProgress = composed.malProgress
        self.aniListProgress = composed.aniListProgress
        self.localMatching = composed.localMatching
        self.malEntityResolver = composed.malEntityResolver
        self.localMatchStore = composed.localMatchStore
        _localDetailsStore = StateObject(wrappedValue: composed.localDetailsStore)
        _localDetails = StateObject(wrappedValue: composed.localDetails)
        self.analyticsUploader = composed.analyticsUploader
        self.widgetSnapshots = composed.widgetSnapshots
        self.refresh = composed.refresh
        self.notifier = composed.notifier
        self.scheduler = composed.scheduler
        self.notificationDelegate = composed.notificationDelegate
        _workNavigator = StateObject(wrappedValue: composed.workNavigator)
        _notificationPrompt = StateObject(wrappedValue: composed.notificationPrompt)
        // Before launch finishes, so a tap that launched the app is delivered (ADR-0021).
        UNUserNotificationCenter.current().delegate = composed.notificationDelegate
        composed.notifier.registerCategories()
        self.extensions = composed.extensions
        self.extensionStorageError = composed.extensionStorageError
        self.imageCache = composed.imageCache
        _downloads = StateObject(wrappedValue: composed.downloads)
        _libraryImporter = StateObject(wrappedValue: composed.libraryImporter)
#if DEBUG
        readMALList = LibraryImportUITestFixture.isRequested ? LibraryImportUITestFixture.readList : composed.readMALList
#else
        readMALList = composed.readMALList
#endif
        self.backup = composed.backup
        self.malDetailStore = composed.malDetailStore
        self.malSourceChoiceStore = composed.malSourceChoiceStore
        self.malDetailFetch = composed.malDetailFetch
        self.analyticsRegion = analyticsRegion
        self.entityResolutionStore = composed.entityResolutionStore; self.listingCountCache = composed.listingCounts
        _library = StateObject(wrappedValue: composed.library)
        _history = StateObject(wrappedValue: composed.history)
        _taste = StateObject(wrappedValue: composed.taste)
        _works = StateObject(wrappedValue: composed.works)
        _queue = StateObject(wrappedValue: composed.queue)
        _updates = StateObject(wrappedValue: composed.updates)
        _engine = StateObject(wrappedValue: composed.engine)
        _account = StateObject(wrappedValue: composed.account)
        _aniListAccount = StateObject(wrappedValue: composed.aniListAccount)
        _sourcePreferences = StateObject(wrappedValue: composed.sourcePreferences)
        _readingModes = StateObject(wrappedValue: composed.readingModes)
        _coverChoices = StateObject(wrappedValue: composed.coverChoices)
        _fulfillment = StateObject(wrappedValue: composed.fulfillment)
        _workSources = StateObject(wrappedValue: composed.workSources)
        _analyticsConsent = StateObject(wrappedValue: composed.analyticsConsent)
        _analytics = StateObject(wrappedValue: composed.analytics)
        _registry = StateObject(wrappedValue: composed.registry)
        _serverSettings = StateObject(wrappedValue: composed.serverSettings)
        let localImporter = LocalImportViewModel()
        localImporter.configure(registry: composed.registry, library: composed.library, works: composed.works,
                                readingModes: composed.readingModes, details: composed.localDetailsStore)
        localImporter.importFinished = composed.analytics.localImportFinished
        _localImporter = StateObject(wrappedValue: localImporter)
        _localFolders = StateObject(wrappedValue: composed.makeLocalFolderCoordinator(importer: localImporter,
            initiallyInBackground: UIApplication.shared.applicationState == .background))
        scheduler.register()
    }
    // swiftlint:enable function_body_length cyclomatic_complexity

#if DEBUG
    /// `-uitest-mal-state <name>`, or nil. Its own property so the initializer and the
    /// launch task read the same answer.
    private static var uiTestAccountState: AppComposition.MALUITestAccountState? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-uitest-mal-state"),
              arguments.indices.contains(index + 1) else { return nil }
        return AppComposition.MALUITestAccountState(rawValue: arguments[index + 1])
    }
#endif

    private static func makeAppLock() -> AppLock {
#if DEBUG
        // `-uitest-app-lock`: on, and answered without a real Face ID prompt. Every other
        // question is refused: the app's own, so a test sees the locked screen and then taps Unlock.
        if ProcessInfo.processInfo.arguments.contains("-uitest-app-lock"),
           let defaults = UserDefaults(suiteName: "app-lock-ui-test") {
            defaults.set(true, forKey: AppLock.enabledKey)
            var questions = 0
            return AppLock(defaults: defaults) { _ in
                questions += 1
                return questions.isMultiple(of: 2) ? .unlocked : .refused
            }
        }
#endif
        return AppLock()
    }

    private var appearance: AppearanceMode {
        AppearanceMode(rawValue: appearanceRaw) ?? .system
    }

    @ViewBuilder private var rootContent: some View {
#if DEBUG
        if let fixture = refererReaderFixture {
            ImageRefererUITestFixture.Reader(storage: fixture, state: fixture.state)
        } else {
            ContentView()
        }
#else
        ContentView()
#endif
    }

    var body: some Scene {
        WindowGroup {
            rootContent
                .tint(Ink.seal)
                .environmentObject(library)
                .environmentObject(appLock)
                .environmentObject(history)
                .environmentObject(taste)
                .environmentObject(works)
                .environmentObject(updates)
                .environmentObject(engine)
                .environmentObject(account)
                .environmentObject(aniListAccount)
                .environmentObject(sourcePreferences)
                .environmentObject(readingModes)
                .environmentObject(backup)
                .environmentObject(coverChoices)
                .environmentObject(downloads)
                .environmentObject(libraryImporter)
                .environment(\.readMALList, readMALList)
                .environmentObject(fulfillment)
                .environmentObject(workSources)
                .environmentObject(analyticsConsent)
                .environmentObject(analytics)
                .environmentObject(registry)
                .environment(\.serverSettings, serverSettings)
                .environmentObject(localMatchStore)
                .environmentObject(localDetailsStore)
                .environmentObject(localDetails)
                .environment(\.localMatchingCoordinator, localMatching)
                .environment(\.malEntityResolver, malEntityResolver)
                .environmentObject(localImporter)
                .environmentObject(localFolders)
                .safeAreaInset(edge: .top, spacing: 0) { LocalFolderCopyBanner(coordinator: localFolders) }
                .environmentObject(workNavigator)
                .environment(\.extensionComposition, extensions)
                .environment(\.extensionStorageError, extensionStorageError)
                .environment(\.imageCache, imageCache)
                .environment(\.malDetailStore, malDetailStore)
                .environment(\.malSourceChoiceStore, malSourceChoiceStore)
                .environment(\.malDetailFetch, malDetailFetch)
                .environment(\.entityResolutionStore, entityResolutionStore)
                .environment(\.listingCountCache, listingCountCache)
                .sheet(isPresented: $notificationPrompt.isPresented,
                       onDismiss: notificationPrompt.dismissed) {
                    NotificationExplainerSheet(
                        onContinue: notificationPrompt.continueToAuthorization,
                        onNotNow: notificationPrompt.notNow)
                }
                .modifier(RestoreProblemAlert(backup: backup))
                .modifier(AppLockCover(lock: appLock, colorScheme: appearance.colorScheme))
                .preferredColorScheme(appearance.colorScheme)
                // `onChange` does not fire for the initial value, so launch needs its
                // own start. `start()` is idempotent, so the `.active` case below
                // arriving first, later, or not at all is all the same.
                .task {
                    await serverSettings.load()
#if DEBUG
                    if ImageRefererUITestFixture.isRequested || ServerSourceUITestFixture.isRequested { return }
#endif
                    let local = (registry.source(id: LocalSource.sourceID) as? LocalSource)?.store ?? .shared
                    await local.refreshAuthoritativeChapterSnapshot()
                    await LocalSeriesMigration.run(local: local, library: library, history: history, works: works)
#if DEBUG
                    if LocalFolderUITestFixture.isRequested {
                        await LocalFolderUITestFixture.seed(localFolders)
                        return
                    }
#endif
                    localFolders.launch()
#if DEBUG
                    if let analyticsRegion {
                        analyticsConsent.updateRegion(storefrontCountryCode: analyticsRegion,
                                                      localeRegionCode: nil)
                    } else {
                        let region = await AnalyticsRegionPolicy.currentRegion()
                        analyticsConsent.updateRegion(storefrontCountryCode: region.storefrontCountryCode,
                                                      localeRegionCode: region.localeRegionCode)
                    }
                    await Self.importUITestFixtureIfRequested(importer: localImporter, registry: registry)
                    if UpdatesUITestFixture.state == nil {
                        queue.start()
                        localDetails.start()
                        refresh.startForeground { [notifier] events in
                            await notifier.schedule(events)
                        }
                    }
#else
                    let region = await AnalyticsRegionPolicy.currentRegion()
                    analyticsConsent.updateRegion(storefrontCountryCode: region.storefrontCountryCode,
                                                  localeRegionCode: region.localeRegionCode)
                    queue.start()
                    localDetails.start()
                    refresh.startForeground { [notifier] events in
                        await notifier.schedule(events)
                    }
#endif
                    // Rebuilds the account from disk before anything asks whether the user
                    // is signed in, then drains whatever a previous session left queued.
                    account.restore()
                    aniListAccount.restore()
#if DEBUG
                    // After `restore()`, so these sit on top of a real signed-in account
                    // rather than replacing one.
                    switch Self.uiTestAccountState {
                    case .refreshing:
                        account.refreshBegan()
                    case .accountSwitch:
                        account.seedPendingAccountSwitchForUITesting(previousUserID: 999_999,
                                                                     pendingCount: 3)
                    case .signedIn, .reauthorizationRequired, .none:
                        break
                    }
#endif
                    malProgress.start()
                    aniListProgress.start()
                    // Collapses the AniList pool's cold start from three rail builds to
                    // two. Without it: build 1 finds no vocabulary and returns `[]` before
                    // seeding at all, build 2 seeds but misses the pool, build 3 finally
                    // has one — and since `load()` is once-per-session, "build" means app
                    // launch. This is an optimization on top of the provider's own kick,
                    // never a replacement for it: that one is the correctness path for a
                    // `Caches/` eviction mid-session, and `refreshIfNeeded` is idempotent,
                    // so both firing is a no-op. Fire-and-forget, so it never blocks Home —
                    // the concern `TagVocabularyStore.cachedVocabulary` is written against.
#if DEBUG
                    if UpdatesUITestFixture.state == nil {
                        await vocabularyStore.refreshIfNeeded()
                    }
#else
                    await vocabularyStore.refreshIfNeeded()
#endif
                    analytics.vocabulary = await vocabularyStore.cachedVocabulary()
                    await analyticsUploader?.drainIfDue()
                }
        }
        .onChange(of: scenePhase) { _, phase in appLock.phaseChanged(phase) }
        .onChange(of: scenePhase) { _, phase in
#if DEBUG
            if ImageRefererUITestFixture.isRequested || ServerSourceUITestFixture.isRequested { return }
#endif
#if DEBUG
            if LocalFolderUITestFixture.isRequested {
                if phase == .background { localFolders.suspendForBackground() }
                if phase == .active { localFolders.returnToForeground() }
                return
            }
#endif
            switch phase {
            case .active:
                downloads.start()
                downloads.appBecameActive()
                localFolders.returnToForeground()
                extensions?.updates?.startForeground()
                analytics.appActive()
                Task { await analyticsUploader?.drainIfDue() }
#if DEBUG
                guard UpdatesUITestFixture.state == nil, !DownloadsUITestFixture.isRequested else { break }
#endif
                queue.start()
                localDetails.start()
                malProgress.start()
                aniListProgress.start()
                refresh.startForeground { [notifier] events in
                    await notifier.schedule(events)
                }
            case .background:
                downloads.appEnteredBackground()
                localFolders.suspendForBackground()
                extensions?.updates?.stopForeground()
                // Stop before flushing: cancellation is what guarantees no attempt
                // record is written after `queue.flush()` has already run.
                queue.stop()
                localDetails.stop()
                // Stop before flushing for the same reason as the metadata queue: no
                // completed request may dirty update state after its final persistence.
                refresh.stopForeground()
                // Same order, same reason: the drain is stopped before the outbox is
                // flushed, so no attempt can be written after the flush has run.
                malProgress.stop()
                aniListProgress.stop()
                // `WorkStore` debounces its saves, and `mint` runs on every page turn —
                // so a reading session that ends by backgrounding the app would otherwise
                // lose whatever the pending timer hadn't written yet (ADR-0007).
                works.flush()
                queue.flush()
                updates.flush()
                // Same reason, one layer up: reading position is throttled while scrolling,
                // and a webtoon session that ends by backgrounding would lose the last
                // couple of seconds of it (ADR-0014).
                history.flush()
                widgetSnapshots.publish(budget: .foreground)
                malProgress.flush()
                aniListProgress.flush()
                scheduler.scheduleNext(from: Date())
            default:
                // `.inactive` is NOT a stop signal (ADR-0010). It arrives for a
                // notification banner or the app switcher, and tearing the pass down
                // several times a minute would lose the skip set for no reason.
                break
            }
        }
    }

#if DEBUG
    /// Hermetic UI runs can ship a CBZ beside the test bundle; the app still exercises the
    /// exact store import path used by the Files picker rather than a UI-only shortcut.
    /// It goes through the app's own importer, so a refusal shows in the real import banner.
    private static func importUITestFixtureIfRequested(importer: LocalImportViewModel,
                                                       registry: SourceRegistry) async {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-uitest-import-fixture"),
              arguments.indices.contains(index + 1),
              let encoded = ProcessInfo.processInfo.environment["MANGACARTA_UI_FIXTURE_BASE64"],
              let data = Data(base64Encoded: encoded),
              registry.source(id: LocalSource.sourceID) is LocalSource else { return }
        // A bare fixture name is a CBZ; a name with its own extension (e.g. `locked.cbr`) keeps it.
        let name = arguments[index + 1].contains(".") ? arguments[index + 1] : arguments[index + 1] + ".cbz"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try? data.write(to: url, options: .atomic)
        await importer.importFilesAndWait([url])
    }
#endif
}

#if DEBUG
/// Launch-only data for the ADR-0021 UI evidence. It uses the real stores and refresh
/// coordinator with a local source, so an XCUITest never treats live source availability as
/// an update signal and never inherits the seeded simulator's library or permissions.
enum UpdatesUITestFixture {
    enum State: String {
        case empty
        case notChecked = "not-checked"
        case refreshComplete = "refresh-complete"
        case updatesFilter = "updates-filter"
        /// One Work carrying two Listings, for the detail-page source picker (ADR-0004).
        /// Reached through the same `-uitest-updates-state` argument: the flag's name
        /// predates its second use, and one seeding path with isolated storage is worth
        /// more than a tidier spelling.
        case twoListings = "two-listings"
        case notificationActions = "notification-actions"
        /// The Updates screen (spec 2026-11-09, slice 2): one Work whose Source answers,
        /// with a discovered chapter it no longer lists, and one whose Source always fails.
        case updatesScreen = "updates-screen"
        /// `updatesScreen` plus four more updated Works, one past Home's summary limit, so
        /// Home shows its "View all" link (slice 3).
        case updatesHomeLink = "updates-home-link"
        /// `updatesHomeLink` plus a real notification for its last Work, scheduled when the
        /// app enters the background, for the notification-tap route (slice 3).
        case notificationTap = "notification-tap"
        case widgetLink = "widget-link"
        /// `updatesScreen` plus a title left on page 2 of its only chapter, 3 pages long, and a
        /// browse Source with a feed: Home with its Continue reading card and every section.
        case continueReading = "continue-reading"

        /// The states built on the Updates screen's two Sources.
        var usesUpdatesScreenSources: Bool {
            [.updatesScreen, .updatesHomeLink, .notificationTap, .widgetLink, .continueReading].contains(self)
        }
    }

    static var state: State? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-uitest-updates-state"),
              arguments.indices.contains(index + 1) else { return nil }
        return State(rawValue: arguments[index + 1])
    }

    /// A relaunch over what the last launch saved: nothing is wiped or seeded again.
    private static var keepsStorage: Bool { ProcessInfo.processInfo.arguments.contains("-uitest-keep-storage") }

    static func freshStorage(for state: State) -> (defaults: UserDefaults, directory: URL) {
        let suite = "updates-ui-test.\(state.rawValue)"
        let defaults = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("MangaCarta-UpdatesUITest-\(state.rawValue)", isDirectory: true)
        if keepsStorage { return (defaults, directory) }
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: directory)
        return (defaults, directory)
    }

    @MainActor
    static func seed(_ state: State, in composition: AppComposition) {
        guard state != .empty, !keepsStorage else { return }
        let sourceID = state == .notificationActions
            ? NotificationActionsUITestSource.sourceID
            : state.usesUpdatesScreenSources ? UpdatesScreenUITestSource.sourceID : UpdatesUITestSource.sourceID
        let title = state == .notificationActions ? "Notification Action Title" : "Fixture Update Title"
        let manga = Manga(id: "update-fixture", sourceId: sourceID,
                          title: title, description: "", status: "ongoing",
                          year: nil, coverURL: nil, malId: nil)
        composition.library.toggle(manga)
        let workId = composition.works.mint(from: manga)
        let listing = ListingKey(manga)

        switch state {
        case .empty, .notChecked, .refreshComplete:
            break
        case .updatesFilter:
            _ = composition.updates.absorb(workId: workId, listing: listing,
                                           rawNumbers: ["1"], now: .now)
            _ = composition.updates.absorb(workId: workId, listing: listing,
                                           rawNumbers: ["1", "2"], now: .now)
        case .twoListings:
            // A second source's copy of the same manga, merged onto the same Work — which
            // is the shape entity resolution leaves behind when two sources converge, and
            // the only shape in which the picker has anything to offer.
            let alternate = Manga(id: "alt-fixture", sourceId: UpdatesUITestAltSource.sourceID,
                                  title: "Fixture Update Title", description: "",
                                  status: "ongoing", year: nil, coverURL: nil, malId: nil)
            let alternateWork = composition.works.mint(from: alternate)
            composition.works.merge(alternateWork, into: workId)
        case .updatesScreen, .updatesHomeLink, .notificationTap, .widgetLink, .continueReading:
            // Chapters 2–4 are new; the Source lists 1–3, so 4 has no chapter behind it.
            _ = composition.updates.absorb(workId: workId, listing: listing,
                                           rawNumbers: ["1"], now: .now)
            _ = composition.updates.absorb(workId: workId, listing: listing,
                                           rawNumbers: ["1", "2", "3", "4"], now: .now)
            let failing = Manga(id: "failing-fixture", sourceId: FailingUpdatesUITestSource.sourceID,
                                title: "Second Fixture Title", description: "", status: "ongoing",
                                year: nil, coverURL: nil, malId: nil)
            composition.library.toggle(failing)
            let failingWork = composition.works.mint(from: failing)
            let yesterday = Date.now.addingTimeInterval(-86_400)
            _ = composition.updates.absorb(workId: failingWork, listing: ListingKey(failing),
                                           rawNumbers: ["1"], now: yesterday)
            _ = composition.updates.absorb(workId: failingWork, listing: ListingKey(failing),
                                           rawNumbers: ["1", "2"], now: yesterday)
            var extraWorks: [(work: WorkID, manga: Manga)] = []
            // Enough Works below the widget link's that its card can scroll right to the top.
            if state == .updatesHomeLink || state == .notificationTap || state == .widgetLink {
                let earlier = Date.now.addingTimeInterval(-3 * 86_400)
                for index in 1...UpdateTuning.homeSummaryLimit - 1 {
                    let extra = Manga(id: "extra-fixture-\(index)", sourceId: UpdatesScreenUITestSource.sourceID,
                                      title: "Extra Fixture Title \(index)", description: "",
                                      status: "ongoing", year: nil, coverURL: nil, malId: nil)
                    composition.library.toggle(extra)
                    let extraWork = composition.works.mint(from: extra)
                    _ = composition.updates.absorb(workId: extraWork, listing: ListingKey(extra),
                                                   rawNumbers: ["1"], now: earlier)
                    _ = composition.updates.absorb(workId: extraWork, listing: ListingKey(extra),
                                                   rawNumbers: ["1", "2"], now: earlier)
                    extraWorks.append((extraWork, extra))
                }
            }
            if state == .continueReading { seedHalfReadTitle(in: composition) }
            if state == .notificationTap, let notified = extraWorks.last {
                // The last Work in the oldest section: off screen until the focus scrolls to it.
                let event = UpdateEvent(workId: notified.work, title: notified.manga.title, newChapterCount: 1,
                                        didExceedCap: false, isAdult: false,
                                        discoveredOrdinals: [ChapterOrdinal.parse("2")!])
                scheduleWhenBackgrounded(event, in: composition)
            }
        case .notificationActions:
            _ = composition.updates.absorb(workId: workId, listing: listing,
                                           rawNumbers: ["1"], now: .now)
            _ = composition.updates.absorb(workId: workId, listing: listing,
                                           rawNumbers: ["1", "2", "3"], now: .now)
            // A real notification for UpdatesUITests.testDeliveredNotificationMarkReadAction,
            // capturing chapter 2 only.
            let event = UpdateEvent(workId: workId, title: manga.title, newChapterCount: 1,
                                    didExceedCap: false, isAdult: false,
                                    discoveredOrdinals: [ChapterOrdinal.parse("2")!])
            scheduleWhenBackgrounded(event, in: composition)
        }
    }

    @MainActor
    private static func seedHalfReadTitle(in composition: AppComposition) {
        let manga = ContinueReadingUITestSource.manga(0)
        if !covers.isEmpty { composition.library.toggle(manga) }
        composition.history.record(manga: manga, chapter: ContinueReadingUITestSource.chapter,
                                   position: ReadingPosition(page: 1),
                                   pageCount: ContinueReadingUITestSource.pageCount)
    }

    /// Builds the notification with the production notifier, so its category and payload are
    /// production's. It is scheduled when the app *enters the background*, so it can never
    /// fire while the app is still in front (a fixed delay from launch did, whenever
    /// permission was already granted).
    @MainActor
    private static func scheduleWhenBackgrounded(_ event: UpdateEvent, in composition: AppComposition) {
        Task { @MainActor in
            guard await composition.notifier.authorizationSummary() != .unavailable else { return }
            if await composition.notifier.shouldOfferAuthorization() {
                await composition.notifier.requestAuthorizationIfNeeded()
            }
            let backgrounded = NotificationCenter.default.notifications(
                named: UIApplication.didEnterBackgroundNotification)
            for await _ in backgrounded {
                await composition.notifier.schedule(
                    [event], trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false))
                break
            }
        }
    }
}

struct UpdatesUITestSource: MangaSource {
    static let sourceID = "updates-ui-test"

    let id = sourceID
    let name = "Update Fixture"

    /// `-uitest-home-feed-fails-once`: Home asks for the popular feed alone, its first load
    /// fails and every later one answers, so a test can show Home's error and then watch
    /// "Try Home Again" clear it. Without the flag the default feeds stay, and the two this
    /// fixture doesn't implement fail on every load.
    private static let homeFeedFailsOnce =
        ProcessInfo.processInfo.arguments.contains("-uitest-home-feed-fails-once")
    private static let homeFeedAttempts = OSAllocatedUnfairLock(initialState: 0)

    var homeFeedCapabilities: Set<SourceOperation> {
        Self.homeFeedFailsOnce ? [.popular] : Set(SourceOperation.discoveryFeeds)
    }

    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] {
        guard Self.homeFeedFailsOnce else { return [] }
        let attempt = Self.homeFeedAttempts.withLock { count in
            count += 1
            return count
        }
        if attempt == 1 { throw URLError(.notConnectedToInternet) }
        return []
    }
    func mangaDetail(id: String) async throws -> MangaDetail {
        MangaDetail(description: "", authors: [], tags: [], contentRating: nil)
    }
    func chapters(mangaId: String) async throws -> [Chapter] {
        [Chapter(id: "fixture-chapter", number: "1", title: nil)]
    }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
}

struct NotificationActionsUITestSource: MangaSource {
    static let sourceID = "notification-actions-ui-test"
    let id = sourceID
    let name = "Notification Actions Fixture"
    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
    func mangaDetail(id: String) async throws -> MangaDetail {
        MangaDetail(description: "", authors: [], tags: [], contentRating: nil)
    }
    func chapters(mangaId: String) async throws -> [Chapter] {
        (1...3).map { Chapter(id: "na-chapter-\($0)", number: "\($0)", title: nil) }
    }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
}

/// The Updates screen's answering Source: chapters 1–3, titled so a row can be found by name.
struct UpdatesScreenUITestSource: MangaSource {
    static let sourceID = "updates-screen-ui-test"
    let id = sourceID
    let name = "Updates Screen Fixture"
    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
    func mangaDetail(id: String) async throws -> MangaDetail {
        MangaDetail(description: "", authors: [], tags: [], contentRating: nil)
    }
    func chapters(mangaId: String) async throws -> [Chapter] {
        (1...3).map { Chapter(id: "us-chapter-\($0)", number: "\($0)", title: "Fixture Chapter \($0)") }
    }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
}

/// The Continue reading card's Source: a popular feed, and one chapter whose pages are images
/// drawn here, so the reader opens without a network.
struct ContinueReadingUITestSource: MangaSource {
    static let sourceID = "continue-reading-ui-test"
    static let pageCount = 3
    static let chapter = Chapter(id: "cr-chapter-1", number: "1", title: nil)

    let id = sourceID
    let name = "Reading Fixture"
    let homeFeedCapabilities: Set<SourceOperation> = [.popular]

    static func manga(_ index: Int) -> Manga {
        Manga(id: "continue-fixture-\(index)", sourceId: sourceID,
              title: index == 0 ? "Half Read Fixture" : "Popular Fixture \(index)",
              description: "", status: "ongoing", year: nil,
              coverURL: index == 0 ? UpdatesUITestFixture.covers.first?.url : nil, malId: nil)
    }

    var supportsCovers: Bool { !UpdatesUITestFixture.covers.isEmpty }
    func covers(mangaId: String) async throws -> [MangaCover] { UpdatesUITestFixture.covers }

    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] {
        offset == 0 ? (1...8).map(Self.manga) : []
    }
    func mangaDetail(id: String) async throws -> MangaDetail {
        MangaDetail(description: "", authors: [], tags: [], contentRating: nil)
    }
    func chapters(mangaId: String) async throws -> [Chapter] { [Self.chapter] }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] {
        try (1...Self.pageCount).map { number in
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("continue-reading-ui-test-\(number).png")
            let size = CGSize(width: 300, height: 450)
            let page = UIGraphicsImageRenderer(size: size).pngData { context in
                UIColor.white.setFill()
                context.fill(CGRect(origin: .zero, size: size))
                ("\(number)" as NSString).draw(at: CGPoint(x: 120, y: 170),
                                               withAttributes: [.font: UIFont.boldSystemFont(ofSize: 90)])
            }
            try page.write(to: url)
            return url
        }
    }
}

extension UpdatesUITestFixture {
    /// `-uitest-covers`: six drawn volume covers for the half-read title, each its own color,
    /// so a test can tell which one a screen shows. The first is the title's own.
    static let covers: [MangaCover] = {
        guard ProcessInfo.processInfo.arguments.contains("-uitest-covers") else { return [] }
        return (1...6).map { volume in
            MangaCover(url: drawnCover("volume-ui-test-\(volume)", number: volume, hue: CGFloat(volume - 1) / 6),
                       volume: "\(volume)")
        }
    }()

    private static func drawnCover(_ name: String, number: Int, hue: CGFloat) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).png")
        let size = CGSize(width: 300, height: 450)
        let cover = UIGraphicsImageRenderer(size: size).pngData { context in
            UIColor(hue: hue, saturation: 0.35, brightness: 0.85, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            ("\(number)" as NSString).draw(at: CGPoint(x: 105, y: 150), withAttributes: [
                .font: UIFont.systemFont(ofSize: 130, weight: .bold), .foregroundColor: UIColor.black])
        }
        try? cover.write(to: url)
        return url
    }

    /// Seven recommendations with drawn covers, in rank order, for the For you carousel.
    static let recommendations: [ScoredManga]? = {
        guard ProcessInfo.processInfo.arguments.contains("-uitest-recommendations") else { return nil }
        let titles = ["Best Pick", "Second Pick", "Third Pick With a Title Long Enough for Two Lines",
                      "Fourth Pick", "Fifth Pick", "Sixth Pick", "Seventh Pick"]
        return titles.enumerated().map { index, title in
            let url = drawnCover("for-you-ui-test-\(index)", number: index + 1, hue: CGFloat(index) / 7)
            let manga = Manga(id: "for-you-fixture-\(index)", sourceId: ContinueReadingUITestSource.sourceID,
                              title: title, description: "", status: "ongoing", year: nil, coverURL: url, malId: nil)
            return ScoredManga(manga: manga, score: Double(7 - index), reason: "Because you read Umbrella")
        }
    }()
}

/// A Source that is registered but never answers: the Updates screen's load-failure row and,
/// through a refresh, its recovery notice.
struct FailingUpdatesUITestSource: MangaSource {
    static let sourceID = "failing-updates-ui-test"
    let id = sourceID
    let name = "Failing Fixture"
    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
    func mangaDetail(id: String) async throws -> MangaDetail { throw URLError(.notConnectedToInternet) }
    func chapters(mangaId: String) async throws -> [Chapter] {
        if ProcessInfo.processInfo.arguments.contains("-uitest-hold-update-chapters") {
            // Keep this Work loading until the test ends, independent of machine speed.
            try await Task.sleep(for: .seconds(3_600))
        }
        throw URLError(.notConnectedToInternet)
    }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
}

/// The second source behind the two-listing fixture. It carries **more** chapters than
/// `UpdatesUITestSource` on purpose: the ranking then has a real winner, so a picker that
/// silently ignored the counts would still look right and this fixture would prove nothing.
struct UpdatesUITestAltSource: MangaSource {
    static let sourceID = "updates-ui-test-alt"

    let id = sourceID
    let name = "Alt Fixture"

    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
    func mangaDetail(id: String) async throws -> MangaDetail {
        MangaDetail(description: "", authors: [], tags: [], contentRating: nil)
    }
    func chapters(mangaId: String) async throws -> [Chapter] {
        (1...3).map { Chapter(id: "alt-chapter-\($0)", number: "\($0)", title: nil) }
    }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
}
#endif
