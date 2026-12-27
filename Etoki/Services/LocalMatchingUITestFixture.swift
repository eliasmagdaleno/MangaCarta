#if DEBUG
import Foundation

enum LocalMatchingUITestFixture {
    struct Storage {
        let defaults: UserDefaults
        let directory: URL
        let localStore: LocalLibraryStore
        let resolver: MALEntityResolver
        let anilist: AniListAPI
    }

    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains("-uitest-local-matching")
    }

    @MainActor static func storage() -> Storage {
        let id = ProcessInfo.processInfo.environment["MANGACARTA_UI_TEST_STORAGE_ID"] ?? UUID().uuidString
        let suite = "local-matching-ui-test.\(id)"
        let defaults = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("MangaCarta-LocalMatchingUITest-\(id)", isDirectory: true)
        // Existing tests always reset. Only a deliberate same-storage relaunch reuses data.
        if !ProcessInfo.processInfo.arguments.contains("-uitest-local-matching-reuse") {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let localStore = LocalLibraryStore(root: directory.appendingPathComponent("LocalLibrary"))
        let resolver = MALEntityResolver(
            store: EntityResolutionStore(defaults: defaults),
            search: { _ in [
                MALCandidate(malId: 9101, titles: ["Provider title", "Series"]),
                MALCandidate(malId: 9102, titles: ["Alternate provider", "Series"])
            ] }, bridgeSearch: { _ in [] })
        let anilist = AniListAPI(transport: { _ in throw LocalMatchingFixtureError.unexpectedNetwork })
        return Storage(defaults: defaults, directory: directory, localStore: localStore,
                       resolver: resolver, anilist: anilist)
    }

    /// Both entries are called "Series"; only the author tells them apart.
    @Sendable static func fetchDetail(_ id: Int) async throws -> MyAnimeListMangaDetail {
        let isFirst = id == 9101
        return MyAnimeListMangaDetail(
            id: id, title: isFirst ? "Provider title" : "Alternate provider",
            synopsis: isFirst ? "The first fixture story." : "The second fixture story.", mainPicture: nil,
            genres: [.init(id: 1, name: isFirst ? "Adventure" : "Mystery")], relatedManga: [], recommendations: [],
            nsfw: .white, authors: [.init(node: .init(firstName: isFirst ? "Aki" : "Ren",
                                                      lastName: isFirst ? "Sora" : "Kato"))])
    }

    @MainActor static func registry(defaults: UserDefaults, localStore: LocalLibraryStore) -> SourceRegistry {
        var sources: [MangaSource] = [LocalSource(store: localStore)]
        if !ProcessInfo.processInfo.arguments.contains("-uitest-local-matching-source-unregistered") {
            sources.append(LocalMatchingFixtureSource())
            if ProcessInfo.processInfo.arguments.contains("-uitest-local-matching-pin") {
                sources.append(LocalMatchingFixtureSource(id: "local-matching-pinned", name: "Pinned Source"))
                sources.append(LocalMatchingFixtureSource(id: "local-matching-ordinary", name: "Ordinary Source"))
            }
        }
        return SourceRegistry(sources: sources, defaults: defaults)
    }

    @MainActor static func seed(_ composition: AppComposition, localStore: LocalLibraryStore) {
        let marker = localStore.root.appendingPathComponent("fixture-seeded")
        guard !FileManager.default.fileExists(atPath: marker.path) else { return }
        let itemID = "local-matching-series-item"
        let record = LocalItemRecord(itemId: itemID, title: "Series", sourceFilename: "series.cbz",
            sha256: "fixture", byteSize: 1, importedAt: Date(),
            chapters: [LocalChapter(number: 1, title: "Local fixture chapter", pageCount: 0, pageFiles: [])],
            comicInfo: ComicInfo(series: "Series", title: "Comic Title", number: "1", volume: nil,
                                 summary: nil, writer: nil, genres: [], frontCoverPageIndex: nil))
        let itemDirectory = localStore.root.appendingPathComponent(itemID, isDirectory: true)
        try? FileManager.default.createDirectory(at: itemDirectory, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(record) {
            try? data.write(to: itemDirectory.appendingPathComponent("item.json"), options: .atomic)
        }
        // Imports hash the normalized series, not its display capitalization.
        let local = Manga(id: LocalSeriesIdentity.seriesID(for: "series"), sourceId: LocalSource.sourceID,
                          title: "Series", description: "", status: "completed", year: nil, coverURL: nil,
                          malId: nil)
        let incumbent = Manga(id: "existing-match", sourceId: LocalMatchingFixtureSource.sourceID,
                              title: "Existing provider work", description: "", status: "ongoing",
                              year: nil, coverURL: nil, malId: 9101)
        composition.library.toggle(local)
        composition.library.toggle(incumbent)
        if ProcessInfo.processInfo.arguments.contains("-uitest-local-matching-pin"),
           let workID = composition.works.workId(for: ListingKey(local)) {
            let pinned = Manga(id: "pinned-other-copy", sourceId: "local-matching-pinned", title: "Pinned companion",
                               description: "", status: "ongoing", year: nil, coverURL: nil, malId: nil)
            _ = composition.works.linkListing(pinned, to: workID)
            _ = composition.works.linkListing(LocalMatchingFixtureSource.ordinaryOpening, to: workID)
            composition.sourcePreferences.choose(ListingKey(pinned), for: workID)
        }
        composition.works.flush()
        try? Data().write(to: marker, options: .atomic)
    }
}

private enum LocalMatchingFixtureError: Error { case unexpectedNetwork }

private struct LocalMatchingFixtureSource: MangaSource {
    static let sourceID = "local-matching-fixture"
    var id = Self.sourceID
    var name = "Fixture Source"
    let publishesExternalIds = true
    var homeFeedCapabilities: Set<SourceOperation> { [.popular] }

    static var ordinaryOpening: Manga {
        Manga(id: "ordinary-copy", sourceId: "local-matching-ordinary", title: "Ordinary remote opening",
              description: "", status: "ongoing", year: nil, coverURL: nil, malId: nil)
    }

    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] {
        [
            Manga(id: "reading-copy-same-9101", sourceId: id, title: "Provider title copy",
                  description: "", status: "ongoing", year: nil, coverURL: nil, malId: 9101),
            Manga(id: "reading-copy-same-9102", sourceId: id, title: "Alternate provider copy",
                  description: "", status: "ongoing", year: nil, coverURL: nil, malId: 9102),
            Manga(id: "reading-copy-idless", sourceId: id, title: "Unlinked title copy",
                  description: "", status: "ongoing", year: nil, coverURL: nil, malId: nil),
            Manga(id: "reading-copy-different", sourceId: id, title: "Different MAL copy",
                  description: "", status: "ongoing", year: nil, coverURL: nil, malId: 9999)
        ]
    }
    func mangaDetail(id: String) async throws -> MangaDetail {
        MangaDetail(description: "Detail from \(self.id) for \(id)", authors: [], tags: [], contentRating: nil)
    }
    func popular(limit: Int, offset: Int) async throws -> [Manga] {
        guard ProcessInfo.processInfo.arguments.contains("-uitest-local-matching-pin"),
              id == Self.sourceID, offset == 0 else { return [] }
        return [Self.ordinaryOpening]
    }
    func chapters(mangaId: String) async throws -> [Chapter] {
        [Chapter(id: "\(id)-\(mangaId)-1", number: "1", title: "Chapter from \(id) for \(mangaId)")]
    }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
}
#endif
