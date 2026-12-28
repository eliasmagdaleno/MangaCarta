#if DEBUG
import Foundation

/// A made-up MyAnimeList list and one Source, so the whole import can be driven without a network.
/// `-uitest-library-import` alone has both; add `-no-source` or `-empty-list` for those states.
enum LibraryImportUITestFixture {
    private static var arguments: [String] { ProcessInfo.processInfo.arguments }
    static var isRequested: Bool { arguments.contains("-uitest-library-import") }

    @MainActor static func storage() -> (defaults: UserDefaults, directory: URL) {
        let suite = "library-import-ui-test"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("Etoki-LibraryImportUITest", isDirectory: true)
        try? FileManager.default.removeItem(at: directory)
        return (defaults, directory)
    }

    @MainActor static func registry(defaults: UserDefaults) -> SourceRegistry {
        SourceRegistry(sources: arguments.contains("-no-source") ? [] : [FixtureSource()], defaults: defaults)
    }

    static func readList() async throws -> MALList {
        guard !arguments.contains("-empty-list") else { return MALList(entries: [], isCutShort: false) }
        return MALList(entries: [
            entry(1, "Paper Lanterns", read: 45), entry(2, "The Quiet Harbor", read: 12),
            entry(3, "Seven Bridges", read: 45), entry(4, "Nowhere To Be Found", read: 3),
            entry(5, "Winter Ledger", status: "completed", read: 20), entry(6, "A Prose Story", type: "light_novel", read: 2)
        ], isCutShort: false)
    }

    private static func entry(_ id: Int, _ title: String, type: String = "manga", status: String = "reading", read: Int) -> MALListEntry {
        MALListEntry(malID: id, title: title, alternativeTitles: nil, coverURL: nil, mediaType: type, totalChapters: nil,
                     nsfw: .white, status: status, chaptersRead: read)
    }

    private struct FixtureSource: MangaSource {
        let id = "library-import-fixture"
        let name = "Fixture Source"
        var publishesExternalIds: Bool { true }

        func search(title: String, limit: Int, offset: Int) async throws -> [Manga] {
            switch title {
            case "Paper Lanterns": return [manga("lanterns", title, malID: 1)]
            case "The Quiet Harbor": return [manga("harbor", "The Quiet Harbor!", malID: nil)]
            case "Seven Bridges": return [manga("bridges", title, malID: 3)]
            default: return []
            }
        }

        func chapters(mangaId: String) async throws -> [Chapter] {
            (1...(mangaId == "bridges" ? 12 : 120)).map { Chapter(id: "\(mangaId)-\($0)", number: "\($0)", title: nil) }
        }

        func mangaDetail(id: String) async throws -> MangaDetail {
            MangaDetail(description: "", authors: [], tags: [], contentRating: nil)
        }
        func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
        func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }

        private func manga(_ id: String, _ title: String, malID: Int?) -> Manga {
            Manga(id: id, sourceId: self.id, title: title, description: "", status: "ongoing", year: 2026,
                  coverURL: nil, malId: malID, contentRating: "safe")
        }
    }
}
#endif
