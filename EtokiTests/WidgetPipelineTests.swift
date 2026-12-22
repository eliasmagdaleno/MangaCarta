import Foundation
import Testing
import UIKit
@testable import Etoki

@MainActor
struct WidgetPipelineTests {
    @Test func redactedBytesAndUnchangedReload() throws {
        let f = WidgetFixture()
        defer { f.clean() }
        f.save("private-title")
        f.read("private-title")
        let reload = WidgetReloadSpy()
        let publisher = WidgetSnapshotPublisher(builder: f.builder(), directory: f.directory, cache: f.cache, registry: f.registry,
                                                reloader: reload)
        publisher.publish(budget: .foreground)
        let url = f.directory.appendingPathComponent("snapshot.json")
        let first = try Data(contentsOf: url)
        let artifact = FileManager.default.temporaryDirectory.appendingPathComponent("WidgetSnapshotFixture")
        try FileManager.default.createDirectory(at: artifact, withIntermediateDirectories: true)
        try first.write(to: artifact.appendingPathComponent("snapshot.json"), options: .atomic)
        let json = try #require(String(data: first, encoding: .utf8))
        #expect(!json.contains("private-title"))
        #expect(!json.contains("fixture-source"))
        let snapshot = try #require(WidgetSnapshot.read(from: url))
        #expect(snapshot.continueReading.first?.isRedacted == true)
        #expect(snapshot.continueReading.first?.progress == nil)
        publisher.publish(budget: .foreground)
        #expect(try Data(contentsOf: url) == first)
        #expect(reload.count == 1)
    }

    @Test func savedOnlyRecencyAndCap() {
        let f = WidgetFixture()
        defer { f.clean() }
        f.defaults.set(true, forKey: AdultContentSetting.key)
        for i in 0..<6 { f.save("title-\(i)"); f.read("title-\(i)") }
        f.read("unsaved")
        let rows = f.builder().build(now: .now).snapshot.continueReading
        #expect(rows.count == 4)
        #expect(rows.map(\.title) == ["title-5", "title-4", "title-3", "title-2"])
        #expect(rows.first?.progress == .inChapter(chapter: "1", page: 3, pageCount: 10))
    }

    @Test func mutedSavedUpdatesAndTrueTotal() {
        let f = WidgetFixture()
        defer { f.clean() }
        for i in 0..<7 {
            let manga = f.manga("title-\(i)")
            if i < 6 { f.library.toggle(manga) }
            let id = f.works.mint(from: manga)
            let listing = ListingKey(manga)
            _ = f.updates.absorb(workId: id, listing: listing, rawNumbers: ["1"], now: .distantPast)
            _ = f.updates.absorb(workId: id, listing: listing, rawNumbers: ["1", "2"], now: Date(timeIntervalSince1970: Double(i)))
            if i == 0 { f.updates.setMuted(true, workId: id) }
        }
        let snapshot = f.builder().build(now: .now).snapshot
        #expect(snapshot.newChapters.count == 4)
        #expect(snapshot.newChaptersTotal == 5)
        #expect(snapshot.newChapters.map(\.date) == [5, 4, 3, 2].map { Date(timeIntervalSince1970: Double($0)) })
    }

    @Test func unknownRatingAndUnknownSourceFailClosed() {
        let f = WidgetFixture()
        defer { f.clean() }
        f.save("book"); f.read("book")
        #expect(f.builder().build(now: .now).snapshot.continueReading.first?.isRedacted == true)
        #expect(f.builder(rating: "erotica").build(now: .now).snapshot.continueReading.first?.isRedacted == true)
        #expect(f.builder(rating: "safe").build(now: .now).snapshot.continueReading.first?.isRedacted == true)
    }

    @Test func registeredSourceRatingEvidence() {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let local = LocalSource(store: LocalLibraryStore(root: root))
        let f = WidgetFixture(sources: [local], sourceID: local.id)
        defer { f.clean() }
        f.save("book"); f.read("book")
        #expect(f.builder().build(now: .now).snapshot.continueReading.first?.isRedacted == false)
        #expect(f.builder(rating: "erotica").build(now: .now).snapshot.continueReading.first?.isRedacted == true)
        #expect(f.builder(rating: "pornographic").build(now: .now).snapshot.continueReading.first?.isRedacted == true)
        #expect(f.builder(rating: "safe").build(now: .now).snapshot.continueReading.first?.isRedacted == false)
    }

    @Test func savedKomgaWorkUsesSharedPrivacyPredicate() {
        let source = ServerTestFeed.source(transport: ServerFixtureTransport([:]))
        let f = WidgetFixture(sources: [source], sourceID: source.id)
        defer { f.clean() }
        f.save("book"); f.read("book")
        let work = f.works.work(f.works.mint(from: f.manga("book")))!
        #expect(AdultSurfacePrivacy.hidesDetails(for: work, registry: f.registry, defaults: f.defaults))
        #expect(f.builder(rating: "safe").build(now: .now).snapshot.continueReading.first?.isRedacted == true)
        f.defaults.set(true, forKey: AdultContentSetting.key)
        #expect(!AdultSurfacePrivacy.hidesDetails(for: work, registry: f.registry, defaults: f.defaults))
        #expect(f.builder().build(now: .now).snapshot.continueReading.first?.title == "book")
    }

    @Test func coverPixelsLimitsAndFileCache() async throws {
        let f = WidgetFixture()
        defer { f.clean() }
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 1900)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 1900))
        }
        let data = try #require(WidgetCoverRenderer.jpeg(image))
        #expect(data.count <= 48 * 1024)
        let small = try #require(UIImage(data: data))
        #expect(small.size.width <= 240 && small.size.height <= 360)
        let file = f.directory.appendingPathComponent("local.jpg")
        try data.write(to: file)
        #expect(await f.cache.cachedImage(for: file) != nil)
    }

    @Test func completedRunHookAndCancellation() async {
        let f = WidgetFixture()
        defer { f.clean() }
        var budgets: [RefreshBudget] = []
        let coordinator = LibraryRefreshCoordinator(works: f.works, library: f.library, history: f.history,
                                                    updates: f.updates, registry: f.registry)
        coordinator.didFinishRun = { budgets.append($0) }
        _ = await coordinator.run(budget: .background(deadline: .distantFuture, maxWorks: 2))
        #expect(budgets.count == 1)
        if case .background(_, let count) = budgets.first { #expect(count == 2) } else { Issue.record("Budget lost") }
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            _ = await coordinator.run(budget: .foreground)
        }
        await task.value
        #expect(budgets.count == 1)
    }

    @Test func publishingCoversIsCacheOnlyAndGarbageCollectsRedaction() async throws {
        let f = WidgetFixture()
        defer { f.clean() }
        f.defaults.set(true, forKey: AdultContentSetting.key)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 500)).image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 300, height: 500))
        }
        let file = f.directory.appendingPathComponent("original.jpg")
        try #require(image.jpegData(compressionQuality: 0.7)).write(to: file)
        f.coverURL = file
        f.save("cover-book"); f.read("cover-book")
        let reload = WidgetReloadSpy()
        let publisher = WidgetSnapshotPublisher(builder: f.builder(), directory: f.directory, cache: f.cache,
                                                registry: f.registry, reloader: reload)
        publisher.publish(budget: .background(deadline: .distantFuture, maxWorks: 1))
        await publisher.waitForCovers()
        let url = f.directory.appendingPathComponent("snapshot.json")
        let row = try #require(WidgetSnapshot.read(from: url)?.continueReading.first)
        let name = try #require(row.coverFile)
        let cover = f.directory.appendingPathComponent("covers").appendingPathComponent(name)
        #expect(FileManager.default.fileExists(atPath: cover.path))
        #expect(reload.count == 2)
        publisher.publish(budget: .foreground)
        await publisher.waitForCovers()
        #expect(reload.count == 2)
        f.defaults.set(false, forKey: AdultContentSetting.key)
        publisher.publish(budget: .foreground)
        await publisher.waitForCovers()
        #expect(!FileManager.default.fileExists(atPath: cover.path))
        let bytes = try Data(contentsOf: url)
        let text = try #require(String(data: bytes, encoding: .utf8))
        #expect(!text.contains("cover-book") && !text.contains("original.jpg") && !text.contains(name))
    }

    @Test func backgroundPublisherNeverFetchesMissingRemoteCover() async {
        let f = WidgetFixture()
        defer { f.clean() }
        f.defaults.set(true, forKey: AdultContentSetting.key)
        f.coverURL = URL(string: "https://fixture.invalid/missing.jpg")
        f.save("book"); f.read("book")
        let cache = ImageCache(directory: f.directory.appendingPathComponent("remote-cache"),
                               resolver: PublicImageResolver(), fetcher: { _ in
            Issue.record("Publishing fetched a remote cover")
            return Data()
        })
        let publisher = WidgetSnapshotPublisher(builder: f.builder(), directory: f.directory, cache: cache,
                                                registry: f.registry, reloader: WidgetReloadSpy())
        publisher.publish(budget: .background(deadline: .distantFuture, maxWorks: 1))
        await publisher.waitForCovers()
        #expect(WidgetSnapshot.read(from: f.directory.appendingPathComponent("snapshot.json"))?
            .continueReading.first?.coverFile == nil)
    }

    @Test func progressUsesNewestEntryAcrossListingsAndCountsUnread() throws {
        let f = WidgetFixture()
        defer { f.clean() }
        f.defaults.set(true, forKey: AdultContentSetting.key)
        f.save("saved")
        let id = f.works.mint(from: f.manga("saved"))
        let alternate = Manga(id: "alternate", sourceId: "another-source", title: "Other title", description: "",
                              status: "unknown", year: nil, coverURL: nil, malId: nil)
        _ = f.works.linkListing(alternate, to: id)
        f.library.setChapterNumbers(["1", "2", "3"], for: "saved")
        f.read("saved")
        f.history.record(manga: alternate, chapter: Chapter(id: "other", number: "2", title: nil),
                         position: ReadingPosition(page: 9), pageCount: 10, at: .distantFuture)
        let row = try #require(f.builder().build(now: .now).snapshot.continueReading.first)
        #expect(row.title == "saved")
        #expect(row.progress == .finishedChapter(chapter: "2", unread: 2))
    }

    @Test func cachedLookupPreservesSourcePolicyIdentity() async throws {
        let f = WidgetFixture()
        defer { f.clean() }
        let url = URL(string: "https://fixture.invalid/shared.jpg")!
        let policy = PageImagePolicy(sourceID: QualifiedSourceID(rawValue: "source-a"), referer: nil)
        let other = PageImagePolicy(sourceID: QualifiedSourceID(rawValue: "source-b"), referer: nil)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { _ in }
        let data = try #require(image.jpegData(compressionQuality: 0.7))
        let diskDirectory = f.directory.appendingPathComponent("policy-cache")
        let disk = ImageDiskCache(directory: diskDirectory, maxBytes: 100_000)
        await disk.store(data, for: ImageCache.key(for: url, pagePolicy: policy))
        let cache = ImageCache(directory: diskDirectory, fetcher: { _ in
            Issue.record("Cache-only lookup fetched")
            return Data()
        })
        #expect(await cache.cachedImage(for: url, pagePolicy: policy) != nil)
        #expect(await cache.cachedImage(for: url, pagePolicy: other) == nil)
        #expect(await cache.cachedImage(for: url) == nil)
    }

    @Test func futureVersionAndMissingContainer() throws {
        let f = WidgetFixture()
        defer { f.clean() }
        let reload = WidgetReloadSpy()
        let publisher = WidgetSnapshotPublisher(builder: f.builder(), directory: nil, cache: f.cache, registry: f.registry,
                                                reloader: reload)
        publisher.publish(budget: .foreground)
        #expect(reload.count == 0)
        let snapshot = WidgetSnapshot(version: 2, generatedAt: .now, continueReading: [], newChapters: [], newChaptersTotal: 0)
        let url = f.directory.appendingPathComponent("future.json")
        try JSONEncoder().encode(snapshot).write(to: url)
        #expect(WidgetSnapshot.read(from: url) == nil)
    }

    @Test func cacheOnlyMissNeverFetches() async {
        let f = WidgetFixture()
        defer { f.clean() }
        let cache = ImageCache(directory: f.directory.appendingPathComponent("cache"), fetcher: { _ in
            Issue.record("Widget cache lookup reached network")
            return Data()
        })
        let image = await cache.cachedImage(for: URL(string: "https://fixture.invalid/cover.jpg")!)
        #expect(image == nil)
    }
}

@MainActor
private final class WidgetReloadSpy: WidgetReloading {
    var count = 0
    func reloadAllTimelines() { count += 1 }
}

@MainActor
private final class WidgetFixture {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let suite = "widget-test-\(UUID().uuidString)"
    let defaults: UserDefaults
    let works: WorkStore
    let library: LibraryStore
    let history: HistoryStore
    let updates: UpdateStateStore
    let registry: SourceRegistry
    let cache: ImageCache
    let sourceID: String
    var coverURL: URL?
    init(sources: [MangaSource] = [], sourceID: String = "fixture-source") {
        self.sourceID = sourceID
        defaults = UserDefaults(suiteName: suite)!
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        works = WorkStore(directory: directory)
        library = LibraryStore(defaults: defaults, works: works)
        history = HistoryStore(defaults: defaults, works: works)
        updates = UpdateStateStore(directory: directory, works: works)
        registry = SourceRegistry(sources: sources, defaults: defaults)
        cache = ImageCache(directory: directory.appendingPathComponent("cache"))
    }
    func manga(_ title: String) -> Manga {
        Manga(id: title, sourceId: sourceID, title: title, description: "", status: "unknown", year: nil, coverURL: coverURL, malId: nil)
    }
    func save(_ title: String) { library.toggle(manga(title)) }
    func read(_ title: String) {
        history.record(manga: manga(title), chapter: Chapter(id: "chapter", number: "1", title: nil),
                       position: ReadingPosition(page: 2), pageCount: 10)
    }
    func builder(rating: String? = nil) -> WidgetSnapshotBuilder {
        WidgetSnapshotBuilder(works: works, library: library, history: history, updates: updates,
                              registry: registry, defaults: defaults, displayedRating: { _ in rating })
    }
    func clean() {
        history.flush(); works.flush(); updates.flush()
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: directory)
    }
}
