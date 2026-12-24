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
        let publisher = WidgetSnapshotPublisher(builder: f.builder(), directory: f.directory, cache: f.cache,
                                                reloader: reload)
        publisher.publish(budget: .foreground)
        let url = f.directory.appendingPathComponent("snapshot.json")
        let first = try Data(contentsOf: url)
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

    @Test func failedWritePurgesAllPublishedDataOnce() async throws {
        let f = WidgetFixture()
        defer { f.clean() }
        f.defaults.set(true, forKey: AdultContentSetting.key)
        f.save("private-title"); f.read("private-title")
        var fails = false
        let reload = WidgetReloadSpy()
        let publisher = WidgetSnapshotPublisher(builder: f.builder(), directory: f.directory, cache: f.cache,
                                                reloader: reload, writer: { data, url in
                if fails { throw CocoaError(.fileWriteOutOfSpace) }
                try data.write(to: url, options: .atomic)
            })
        publisher.publish(budget: .foreground)
        await publisher.waitForCovers()
        let covers = f.directory.appendingPathComponent("covers")
        try Data([1]).write(to: covers.appendingPathComponent("old.jpg"))
        fails = true
        f.defaults.set(false, forKey: AdultContentSetting.key)
        publisher.publish(budget: .foreground)
        #expect(!FileManager.default.fileExists(atPath: f.directory.appendingPathComponent("snapshot.json").path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: covers.path).isEmpty)
        #expect(reload.count == 2)
        publisher.publish(budget: .foreground)
        #expect(reload.count == 2)
    }

    @Test func directorySelection() {
        let app = URL(fileURLWithPath: "/app"), fixture = URL(fileURLWithPath: "/fixture")
        let group = URL(fileURLWithPath: "/group"), tmp = URL(fileURLWithPath: "/tmp")
        func select(_ directory: URL, _ args: [String] = [], _ host: Bool = false) -> URL? {
            WidgetDirectory.select(directory: directory, locations: (app, group, tmp), arguments: args, unitTestHost: host,
                                   injected: nil)
        }
        #expect(select(app) == group)
        #expect(select(app, ["-uitest-launch"]) == app.appendingPathComponent("Widgets"))
        #expect(select(fixture, [], true) == fixture.appendingPathComponent("Widgets"))
        #expect(select(app, [], true) == tmp.appendingPathComponent("WidgetUnitTestHost"))
        #expect(WidgetDirectory.select(directory: app, locations: (app, group, tmp), arguments: [], unitTestHost: true,
                                       injected: fixture) == fixture)
    }

    @Test func legacyNilSourceCountsUnread() throws {
        let f = WidgetFixture(sourceID: LegacySourceID.unattributed)
        defer { f.clean() }
        let item = LibraryItem(id: "legacy", title: "legacy", coverURL: nil, chapterNumbers: ["1", "2"], sourceId: nil)
        f.defaults.set(try JSONEncoder().encode([item]), forKey: "library.items")
        let library = LibraryStore(defaults: f.defaults, works: f.works)
        f.defaults.set(true, forKey: AdultContentSetting.key)
        f.history.record(manga: f.manga("legacy"), chapter: Chapter(id: "one", number: "1", title: nil),
                         position: ReadingPosition(page: 9), pageCount: 10)
        let builder = WidgetSnapshotBuilder(works: f.works, library: library, history: f.history, updates: f.updates,
                                            registry: f.registry, coverChoices: f.coverChoices, defaults: f.defaults)
        #expect(builder.build(now: .now).snapshot.continueReading.first?.progress == .finishedChapter(chapter: "1", unread: 1))
    }

    @Test func publisherUsesSourcePolicyAndPrivacyBytes() async throws {
        let server = ServerTestFeed.source(transport: ServerFixtureTransport([:]))
        for source in [nil, server as MangaSource?, ReviewSource(isNSFW: true)] {
            let f = WidgetFixture(sources: source.map { [$0] } ?? [], sourceID: source?.id ?? "unknown")
            defer { f.clean() }
            f.save("secret-title"); f.read("secret-title")
            let id = f.works.mint(from: f.manga("secret-title")), key = ListingKey(f.manga("secret-title"))
            _ = f.updates.absorb(workId: id, listing: key, rawNumbers: ["1"], now: .distantPast)
            _ = f.updates.absorb(workId: id, listing: key, rawNumbers: ["1", "2"], now: .now)
            let publisher = WidgetSnapshotPublisher(builder: f.builder(), directory: f.directory, cache: f.cache,
                                                reloader: WidgetReloadSpy())
            publisher.publish(budget: .foreground)
            await publisher.waitForCovers()
            let url = f.directory.appendingPathComponent("snapshot.json")
            let text = try String(contentsOf: url, encoding: .utf8)
            let snapshot = try #require(WidgetSnapshot.read(from: url))
            #expect(snapshot.continueReading.count == 1 && snapshot.newChapters.count == 1)
            #expect(!text.contains("secret-title") && !text.contains("chapter") && !text.contains("coverFile"))
        }
        let source = ReviewSource()
        let f = WidgetFixture(sources: [source], sourceID: source.id)
        defer { f.clean() }
        f.coverURL = URL(string: "https://fixture.invalid/policy.jpg")!
        f.save("book"); f.read("book")
        let image = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { _ in }
        let disk = ImageDiskCache(directory: f.directory.appendingPathComponent("cache"), maxBytes: 100_000)
        await disk.store(try #require(image.jpegData(compressionQuality: 0.7)),
                         for: ImageCache.key(for: f.coverURL!, pagePolicy: source.coverImagePolicy))
        let publisher = WidgetSnapshotPublisher(builder: f.builder(), directory: f.directory, cache: f.cache,
                                                reloader: WidgetReloadSpy())
        publisher.publish(budget: .foreground)
        await publisher.waitForCovers()
        #expect(WidgetSnapshot.read(from: f.directory.appendingPathComponent("snapshot.json"))?.continueReading.first?.coverFile != nil)
    }

    /// ADR-0031: the chosen cover replaces the Listing's own once the app has it, and until
    /// then, or when its Source goes, the widget keeps the own cover.
    @Test func chosenCoverIsUsedWhenCachedAndOwnCoverOtherwise() async throws {
        let source = ReviewSource(supportsCovers: true)
        let f = WidgetFixture(sources: [source], sourceID: source.id)
        defer { f.clean() }
        func draw(_ name: String, width: CGFloat) throws -> URL {
            let url = f.directory.appendingPathComponent(name)
            let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: 30)).image { _ in }
            try #require(image.pngData()).write(to: url)
            return url
        }
        f.coverURL = try draw("own.png", width: 20)
        f.save("book"); f.read("book")
        let work = try #require(f.works.workId(for: ListingKey(f.manga("book"))))
        let publisher = WidgetSnapshotPublisher(builder: f.builder(), directory: f.directory, cache: f.cache,
                                                reloader: WidgetReloadSpy())
        func shownFile() async throws -> String {
            publisher.publish(budget: .foreground)
            await publisher.waitForCovers()
            let snapshot = WidgetSnapshot.read(from: f.directory.appendingPathComponent("snapshot.json"))
            return try #require(snapshot?.continueReading.first?.coverFile)
        }
        let own = try await shownFile()

        let missing = f.directory.appendingPathComponent("chosen.png")
        f.coverChoices.choose(missing, from: ListingKey(f.manga("book")), for: work)
        #expect(try await shownFile() == own)

        _ = try draw("chosen.png", width: 10)
        let chosen = try await shownFile()
        #expect(chosen != own)
        let files = try FileManager.default.contentsOfDirectory(atPath: f.directory.appendingPathComponent("covers").path)
        #expect(files == [chosen])

        f.coverChoices.clearChoice(for: work)
        #expect(try await shownFile() == own)
    }

    @Test func unencodableCoverDoesNotBlockLaterRows() async throws {
        let f = WidgetFixture()
        defer { f.clean() }
        f.defaults.set(true, forKey: AdultContentSetting.key)
        for width in [12, 11] {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: 10), format: format).image { _ in }
            let url = f.directory.appendingPathComponent("cover-\(width).png")
            try #require(image.pngData()).write(to: url)
            f.coverURL = url
            f.save("book-\(width)"); f.read("book-\(width)")
        }
        let publisher = WidgetSnapshotPublisher(builder: f.builder(), directory: f.directory, cache: f.cache,
                                                reloader: WidgetReloadSpy(), render: { image in
                image.size.width == 11 ? nil : WidgetCoverRenderer.jpeg(image)
            })
        publisher.publish(budget: .foreground)
        await publisher.waitForCovers()
        let rows = try #require(WidgetSnapshot.read(from: f.directory.appendingPathComponent("snapshot.json"))).continueReading
        #expect(rows.map(\.title) == ["book-11", "book-12"])
        #expect(rows[0].coverFile == nil && rows[1].coverFile != nil)
    }

    @Test func noiseCoverLimits() throws {
        for monochrome in [false, true] {
            let image = try noiseImage(monochrome: monochrome)
            let high = try #require(image.jpegData(compressionQuality: 0.7))
            let low = try #require(image.jpegData(compressionQuality: 0.5))
            #expect(high.count > 48 * 1024)
            if !monochrome { #expect(low.count <= 48 * 1024) }
            let result = WidgetCoverRenderer.jpeg(image)
            #expect(monochrome ? result == nil : (result != nil && result!.count <= 48 * 1024))
        }
    }

    @Test func cancellationDuringSuspendedFetchHasNoCallback() async {
        let gate = ReviewFetchGate()
        let source = ReviewSource(gate: gate)
        let f = WidgetFixture(sources: [source], sourceID: source.id)
        defer { f.clean() }
        f.save("suspended")
        var calls = 0
        let coordinator = LibraryRefreshCoordinator(works: f.works, library: f.library, history: f.history,
            updates: f.updates, registry: f.registry, didFinishRun: { _ in calls += 1 })
        let task = Task { await coordinator.run(budget: .foreground) }
        await gate.waitUntilFetching()
        task.cancel()
        await gate.release()
        _ = await task.value
        #expect(calls == 0)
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
        let publisher = WidgetSnapshotPublisher(builder: f.builder(), directory: f.directory, cache: f.cache, reloader: reload)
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
        let publisher = WidgetSnapshotPublisher(builder: f.builder(), directory: f.directory, cache: cache, reloader: WidgetReloadSpy())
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
        let publisher = WidgetSnapshotPublisher(builder: f.builder(), directory: nil, cache: f.cache,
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
    let coverChoices: CoverChoiceStore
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
        coverChoices = CoverChoiceStore(defaults: defaults, works: works, registry: registry)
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
                              registry: registry, coverChoices: coverChoices,
                              defaults: defaults, displayedRating: { _ in rating })
    }
    func clean() {
        history.flush(); works.flush(); updates.flush()
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: directory)
    }
}

private struct ReviewSource: MangaSource {
    var isNSFW = false
    var gate: ReviewFetchGate?
    var supportsCovers = false
    let id = "review-source"
    var name: String { id }
    var pageImagePolicy: PageImagePolicy? { PageImagePolicy(sourceID: QualifiedSourceID(rawValue: id), referer: nil) }
    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
    func mangaDetail(id: String) async throws -> MangaDetail {
        MangaDetail(description: "", authors: [], tags: [], contentRating: nil)
    }
    func chapters(mangaId: String) async throws -> [Chapter] {
        if let gate { await gate.fetch() }
        return []
    }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
}

private func noiseImage(monochrome: Bool) throws -> UIImage {
    var state: UInt64 = 12345
    var bytes = [UInt8](repeating: 255, count: 240 * 360 * 4)
    for pixel in 0..<(240 * 360) {
        for channel in 0..<3 {
            state = state &* 6364136223846793005 &+ 1
            bytes[pixel * 4 + channel] = UInt8(truncatingIfNeeded: state >> 32)
        }
        if !monochrome { for channel in 0..<3 { bytes[pixel * 4 + channel] /= 2 } }
    }
    let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
    let image = try #require(CGImage(width: 240, height: 360, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 960,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    return UIImage(cgImage: image)
}

private actor ReviewFetchGate {
    private var fetching = false
    private var started: CheckedContinuation<Void, Never>?
    private var suspended: CheckedContinuation<Void, Never>?
    func fetch() async {
        await withCheckedContinuation { continuation in
            suspended = continuation
            fetching = true
            started?.resume(); started = nil
        }
    }
    func waitUntilFetching() async {
        if fetching { return }
        await withCheckedContinuation { started = $0 }
    }
    func release() { suspended?.resume(); suspended = nil }
}
