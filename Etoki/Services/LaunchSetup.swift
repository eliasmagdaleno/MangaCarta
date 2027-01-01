import Foundation

/// What a launch builds the app from: the real storage and services, or a UI test's stand-ins.
///
/// A new stand-in needs one field here and one argument in `makeComposition`. A new UI test
/// scenario belongs in `LaunchSetup+UITests.swift` and should need no change to `EtokiApp`.
@MainActor
struct LaunchSetup {
    var defaults = UserDefaults.standard
    var directory = WorkStore.applicationSupportDirectory()
    var registry: SourceRegistry?
    var malCredentials: MALCredentialStore?
    var malPreferences: MALAccountPreferenceStore?
    var anilist: AniListAPI?
    var malResolver: MALEntityResolver?
    var entityResolutionStore: EntityResolutionStore?
    var malDetailStore: MALDetailStore?
    var malDetailFetch: @Sendable (Int) async throws -> MyAnimeListMangaDetail = {
        try await MyAnimeListAPI.mangaDetail(id: $0)
    }
    var aniListReception: AniListReceptionCache.Fetch?
    var malSourceChoiceStore: MALSourceChoiceStore?
    var imageCache: ImageCache?
    var serverCredentials: ServerCredentialStore?
    var serverTransport: ServerSettingsViewModel.TransportFactory?
    var serverSavedTransport: (@Sendable (ServerRecord) -> any ServerTransport)?
    var serverImageFetcher: (any URLSessionDataFetching)?
    var repositoryTransport: (any RepositoryTransport)?
    var listingCountDirectory: URL?
    var downloadMonitor: (any DownloadNetworkMonitoring)?
    var analyticsNoticeSuppressed = false
#if DEBUG
    /// Used by `seed` once the app is built, not by the app itself.
    var localStore: LocalLibraryStore?
    var analyticsRegion: String?
    var refererFixture: ImageRefererUITestFixture.Storage?
#endif

    /// This launch's setup. A release build reads no launch arguments, so nothing can talk it out
    /// of the reader's own library or account.
    static func current() -> LaunchSetup {
        var setup = LaunchSetup()
#if DEBUG
        setup.applyUITestScenario()
#endif
        return setup
    }

    func makeComposition() -> AppComposition {
        AppComposition(defaults: defaults, directory: directory,
                       malCredentials: malCredentials,
                       malPreferences: malPreferences,
                       anilist: anilist,
                       malResolver: malResolver,
                       entityResolutionStore: entityResolutionStore,
                       malDetailStore: malDetailStore,
                       malDetailFetch: malDetailFetch,
                       aniListReception: aniListReception,
                       registry: registry,
                       imageCache: imageCache,
                       serverCredentials: serverCredentials,
                       serverTransport: serverTransport,
                       serverSavedTransport: serverSavedTransport,
                       serverImageFetcher: serverImageFetcher,
                       repositoryTransport: repositoryTransport,
                       malSourceChoiceStore: malSourceChoiceStore,
                       listingCountDirectory: listingCountDirectory,
                       downloadMonitor: downloadMonitor,
                       analyticsNoticeSuppressed: analyticsNoticeSuppressed)
    }
}
