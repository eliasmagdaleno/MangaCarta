#if DEBUG
import Foundation
import UIKit

/// A title whose chapters can be downloaded with no real network (ADR-0034). `-uitest-downloads`
/// starts fresh. `-uitest-downloads-offline` reopens the same storage with no Source and every load
/// failing, which is what a reader has on a plane after removing the Source.
enum DownloadsUITestFixture {
    static var isOffline: Bool { ProcessInfo.processInfo.arguments.contains("-uitest-downloads-offline") }
    static var isRequested: Bool { isOffline || ProcessInfo.processInfo.arguments.contains("-uitest-downloads") }

    static let manga = Manga(id: "ink-harbor", sourceId: "downloads-fixture", title: "Ink Harbor",
                             description: "A lighthouse keeper draws the ships that never arrive.", status: "ongoing",
                             year: 2026, coverURL: URL(string: "https://downloads.invalid/cover-0.png"), malId: nil)

    struct Storage {
        let defaults: UserDefaults
        let directory: URL
        let registry: SourceRegistry
        let cache: ImageCache
        let monitor: any DownloadNetworkMonitoring
    }

    @MainActor static func storage() -> Storage {
        let id = ProcessInfo.processInfo.environment["MANGACARTA_UI_TEST_STORAGE_ID"] ?? "manual"
        let suite = "downloads-ui-test-\(id)"
        let defaults = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("Etoki-DownloadsUITest-\(id)", isDirectory: true)
        if !isOffline {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let offline = isOffline
        // A new cache each launch, so an offline page can only come from a download.
        let cache = ImageCache(directory: directory.appendingPathComponent("cache-\(UUID().uuidString)"),
                               resolver: FixtureResolver(), fetcher: { url in
            if offline { throw URLError(.notConnectedToInternet) }
            try await Task.sleep(for: .milliseconds(150))
            return await page(named: url.deletingPathExtension().lastPathComponent)
        })
        return Storage(defaults: defaults, directory: directory,
                       registry: SourceRegistry(sources: offline ? [] : [FixtureSource()], defaults: defaults),
                       cache: cache, monitor: FixtureNetwork(network: offline ? .offline : .wifi))
    }

    @MainActor static func seed(_ composition: AppComposition) {
        if composition.library.item(for: ListingKey(manga)) == nil { composition.library.toggle(manga) }
    }

    @MainActor private static func page(named name: String) -> Data {
        let size = CGSize(width: 600, height: 900)
        return UIGraphicsImageRenderer(size: size).pngData { context in
            UIColor(white: 0.96, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor.black.setStroke()
            for (index, height) in [260.0, 200, 300].enumerated() {
                let top = 30 + Double(index) * 285
                UIBezierPath(rect: CGRect(x: 30, y: top, width: 540, height: height)).stroke()
            }
            NSAttributedString(string: name, attributes: [.font: UIFont.boldSystemFont(ofSize: 54)])
                .draw(at: CGPoint(x: 60, y: 60))
        }
    }

    private struct FixtureResolver: HostNameResolving {
        func addresses(for host: String) async throws -> [String] { ["93.184.216.34"] }
    }

    private final class FixtureNetwork: DownloadNetworkMonitoring {
        private let network: DownloadNetwork
        init(network: DownloadNetwork) { self.network = network }
        @MainActor func start(_ changed: @escaping @MainActor (DownloadNetwork) -> Void) { changed(network) }
    }

    private struct FixtureSource: MangaSource {
        let id = "downloads-fixture"
        let name = "Harbor Press"

        func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
        func popular(limit: Int, offset: Int) async throws -> [Manga] { offset == 0 ? [DownloadsUITestFixture.manga] : [] }
        func newTitles(limit: Int, offset: Int) async throws -> [Manga] { [] }
        func latestUpdates(limitTitles: Int, offset: Int) async throws -> [MangaUpdate] { [] }
        func mangaDetail(id: String) async throws -> MangaDetail {
            MangaDetail(description: DownloadsUITestFixture.manga.description, authors: ["M. Okada"], tags: [], contentRating: "safe",
                        status: DownloadsUITestFixture.manga.status, year: DownloadsUITestFixture.manga.year)
        }
        func chapters(mangaId: String) async throws -> [Chapter] {
            (1...12).map { Chapter(id: "ch\($0)", number: "\($0)", title: "Tide \($0)") }
        }
        func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] {
            (1...4).compactMap { URL(string: "https://downloads.invalid/\(chapterId)-\($0).png") }
        }
    }
}
#endif
