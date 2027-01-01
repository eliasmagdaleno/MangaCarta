import SwiftUI

@MainActor
final class MALHubRailsViewModel: ObservableObject {
    @Published private(set) var related: [MALDiscoveryCandidate] = []
    @Published private(set) var similar: [MALDiscoveryCandidate] = []
    /// Published before the rails, which still have to look for each title on the reader's Sources.
    @Published private(set) var detail: MyAnimeListMangaDetail?
    @Published private(set) var isLoading = false

    private let registry: SourceRegistry
    private let provider: MoreLikeThisProvider?
    private let fetchDetail: @Sendable (Int) async throws -> MyAnimeListMangaDetail
    private let showAdultContent: () -> Bool
    private var loadedFor: String?

    init(registry: SourceRegistry, provider: MoreLikeThisProvider? = nil,
         showAdultContent: @escaping () -> Bool = AdultContentSetting.current,
         fetchDetail: @escaping @Sendable (Int) async throws -> MyAnimeListMangaDetail = {
             try await MyAnimeListAPI.mangaDetail(id: $0)
         }) {
        self.registry = registry
        self.provider = provider
        self.showAdultContent = showAdultContent
        self.fetchDetail = fetchDetail
    }

    func load(for manga: Manga, detailStore: MALDetailStore,
              fetchDetail: (@Sendable (Int) async throws -> MyAnimeListMangaDetail)? = nil,
              entityStore: EntityResolutionStore? = nil) async {
        // The id too: a title matched while its page is open has something new to load.
        let key = "\(manga.id)#\(manga.malId.map(String.init) ?? "")"
        guard loadedFor != key else { return }
        loadedFor = key
        isLoading = true
        defer { isLoading = false }
        let registry = registry
        let provider = provider ?? MoreLikeThisProvider(
            store: entityStore ?? .shared,
            detailStore: detailStore,
            fetchDetail: fetchDetail ?? self.fetchDetail,
            permitsTitleSearch: { registry.permitsExternalMatching(sourceID: $0) },
            source: { registry.externalIdSource })
        detail = await provider.detail(for: manga)
        guard detail != nil, let discovery = await provider.detailDiscovery(
            for: manga,
            showAdultContent: showAdultContent(),
            admits: { registry.admitsForDiscovery($0) }) else { return }
        related = discovery.related
        similar = discovery.similar
    }
}

enum MALHubCardAccessibility {
    static func label(for candidate: MALDiscoveryCandidate) -> String {
        let reason: String
        switch candidate.reason {
        case .related(_, let label): reason = label.lowercased()
        case .recommendation: reason = "recommended by MyAnimeList"
        }
        let availability = candidate.resolvedListing == nil
            ? "not on your Sources"
            : "on your Sources"
        return "\(candidate.title), \(reason), \(availability)"
    }
}
