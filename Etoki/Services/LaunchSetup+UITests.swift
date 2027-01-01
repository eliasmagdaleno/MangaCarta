#if DEBUG
import Foundation

/// Every UI test scenario: what it stands in for, and what it puts there once the app is built.
extension LaunchSetup {
    mutating func applyUITestScenario() {
        if ImageRefererUITestFixture.isRequested {
            do { refererFixture = try ImageRefererUITestFixture.storage() } catch {
                preconditionFailure("Invalid hermetic reader fixture: \(error)")
            }
        }
        if ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("-uitest-") }) {
            // No scenario may ask the live site for a score.
            aniListReception = { _ in throw AniListError.notFound }
        }
        applyStorage()
        applyAdjustments()
        analyticsNoticeSuppressed = analyticsRegion == nil
            && ProcessInfo.processInfo.arguments.contains { $0.hasPrefix("-uitest-") }
    }

    // swiftlint:disable cyclomatic_complexity
    /// The scenarios that bring their own storage. The first one asked for wins.
    private mutating func applyStorage() {
        if ServerSourceUITestFixture.isRequested {
            do {
                let storage = try ServerSourceUITestFixture.storage()
                defaults = storage.defaults; directory = storage.directory; registry = storage.registry
                serverCredentials = storage.credentials
                let transport = storage.transport
                serverTransport = { _, _ in transport }
                serverSavedTransport = { _ in transport }
                serverImageFetcher = transport
                anilist = AniListAPI(transport: { _ in throw ServerError.unreachable })
                (malCredentials, malPreferences) = AppComposition.ephemeralMALAccount()
            } catch { preconditionFailure("Invalid hermetic server fixture") }
        } else if let refererFixture {
            defaults = refererFixture.defaults
            directory = refererFixture.directory
            registry = refererFixture.registry
            imageCache = refererFixture.cache
        } else if DownloadsUITestFixture.isRequested {
            let storage = DownloadsUITestFixture.storage()
            defaults = storage.defaults
            directory = storage.directory
            registry = storage.registry
            imageCache = storage.cache
            downloadMonitor = storage.monitor
            (malCredentials, malPreferences) = AppComposition.ephemeralMALAccount()
        } else if LocalMatchingUITestFixture.isRequested {
            let storage = LocalMatchingUITestFixture.storage()
            defaults = storage.defaults
            directory = storage.directory
            malResolver = storage.resolver
            localStore = storage.localStore
            anilist = storage.anilist
            malDetailFetch = LocalMatchingUITestFixture.fetchDetail
            registry = LocalMatchingUITestFixture.registry(defaults: defaults, localStore: storage.localStore)
        } else if LibraryMigrateUITestFixture.isRequested {
            let storage = LibraryMigrateUITestFixture.storage()
            defaults = storage.defaults
            directory = storage.directory
            listingCountDirectory = storage.directory.appendingPathComponent("ListingCounts")
            registry = LibraryMigrateUITestFixture.registry(defaults: defaults)
            malDetailFetch = { id in
                MyAnimeListMangaDetail(id: id, title: "Fixture title", synopsis: "", mainPicture: nil,
                                       genres: [], relatedManga: [], recommendations: [], nsfw: .white,
                                       alternativeTitles: .init(synonyms: [], en: nil, ja: nil))
            }
        } else if LibraryImportUITestFixture.isRequested {
            (defaults, directory) = LibraryImportUITestFixture.storage()
            registry = LibraryImportUITestFixture.registry(defaults: defaults)
            (malCredentials, malPreferences) = AppComposition.seededMALAccount(.signedIn)
        } else if let region = AnalyticsUITestFixture.region {
            let storage = AnalyticsUITestFixture.storage()
            defaults = storage.defaults
            directory = storage.directory
            analyticsRegion = region
        } else if let fixtureState = MALHubUITestFixture.state {
            let storage = MALHubUITestFixture.storage()
            defaults = storage.defaults
            directory = storage.directory
            malDetailStore = storage.detailStore
            malSourceChoiceStore = storage.choiceStore
            entityResolutionStore = storage.entityStore
            listingCountDirectory = storage.directory.appendingPathComponent("ListingCounts")
            malDetailFetch = MALHubUITestFixture.fetchDetail
            aniListReception = MALHubUITestFixture.fetchReception
            registry = MALHubUITestFixture.registry(state: fixtureState, defaults: defaults)
        } else if TitleSourcesUITestFixture.isRequested {
            let storage = TitleSourcesUITestFixture.storage()
            defaults = storage.defaults
            directory = storage.directory
            entityResolutionStore = storage.entityStore
            malDetailFetch = TitleSourcesUITestFixture.fetchDetail
            listingCountDirectory = storage.directory.appendingPathComponent("ListingCounts")
            registry = TitleSourcesUITestFixture.registry(defaults: defaults)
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
            registry = SourceRegistry(sources: [LocalSource(store: local)])
        } else if ProcessInfo.processInfo.arguments.contains("-uitest-mal-signed-out") {
            (malCredentials, malPreferences) = AppComposition.ephemeralMALAccount()
        } else if let state = Self.accountState {
            // The other account states, on the same ephemeral stores and for the same
            // reason: a screenshot of "signed in" must not be of the real account.
            (malCredentials, malPreferences) = AppComposition.seededMALAccount(state)
        }
    }

    /// These run after `applyStorage` and may replace part of it.
    private mutating func applyAdjustments() {
        if let updateState = UpdatesUITestFixture.state {
            let storage = UpdatesUITestFixture.freshStorage(for: updateState)
            defaults = storage.defaults
            directory = storage.directory
            // The picker only exists when two sources are registered, so this state is
            // the one that registers a second.
            registry = updateState == .twoListings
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
            registry = SourceRegistry(sources: [])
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
    }
    // swiftlint:enable cyclomatic_complexity

    /// Fills the built app with what the scenario needs.
    func seed(_ composed: AppComposition) {
        if let transport = repositoryTransport as? RepositoryTrustUITestTransport,
           let extensions = composed.extensions,
           let index = ProcessInfo.processInfo.arguments.firstIndex(of: "-uitest-repository-state"),
           ProcessInfo.processInfo.arguments.indices.contains(index + 1) {
            let state = ProcessInfo.processInfo.arguments[index + 1]
            Task { await RepositoryTrustUITestFixture.seed(extensions, transport: transport, state: state) }
        }
        if let localStore, LocalMatchingUITestFixture.isRequested {
            LocalMatchingUITestFixture.seed(composed, localStore: localStore)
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
    }

    /// `-uitest-mal-state <name>`, or nil. Its own property so the setup and the
    /// app's launch task read the same answer.
    static var accountState: AppComposition.MALUITestAccountState? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-uitest-mal-state"),
              arguments.indices.contains(index + 1) else { return nil }
        return AppComposition.MALUITestAccountState(rawValue: arguments[index + 1])
    }
}
#endif
