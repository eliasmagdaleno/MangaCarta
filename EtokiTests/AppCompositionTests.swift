//
//  AppCompositionTests.swift
//  EtokiTests
//
//  The one thing every other test cannot see: whether the *app* wires the graph the way
//  the ADRs say it does. Every engine test builds its own engine and passes its own
//  `tagBlocked`, so deleting that argument from the composition root breaks none of them —
//  the rail would simply stop explaining itself, silently, which is the exact failure
//  ADR-0015 exists to prevent.
//
//  These build the real `AppComposition` against a temp directory and an isolated
//  `UserDefaults`. No network: every assertion below is on a *closed* gate, and the engine
//  refuses before it ever asks a provider for candidates.
//
//  **The view branch stays manual, deliberately.** `HomeView.swift:74` renders
//  `ForYouUnavailableNotice` for the state these tests drive, and covering *that* would need
//  a launch-argument seam shipping in the app — to test one `else if` whose decision is
//  already asserted here and in the engine's own rail-state tests. It is verified instead by
//  the two-phase simulator recipe in the 2026-08-08 handoff, which is also the only tool that
//  could have caught ADR-0015's amendment 6 (a notice that read as an error banner). The
//  identifier `forYouUnavailableNotice` is in place if that trade is ever revisited.
//

import UserNotifications
import XCTest
@testable import Etoki

@MainActor
final class AppCompositionTests: XCTestCase {
    private var directory: URL!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        directory = makeTestDirectory("AppCompositionTests")
            .appendingPathComponent("AppCompositionTests-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defaults = makeTestDefaults("AppCompositionTests")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
        super.tearDown()
    }

    private func makeComposition() -> AppComposition {
        AppComposition(defaults: defaults, directory: directory)
    }

    /// Analytics Amendment 3 item 7: a build with no host (this one) has nothing that can upload.
    func testWidgetPublisherIsWiredOnce() async throws {
        let widgetDirectory = directory.appendingPathComponent("FixtureWidgets")
        let composition = AppComposition(defaults: defaults, directory: directory,
                                         registry: SourceRegistry(sources: [], defaults: defaults), widgetDirectory: widgetDirectory)
        _ = await composition.refresh.run(budget: .foreground)
        let file = widgetDirectory.appendingPathComponent("snapshot.json")
        let first = try Data(contentsOf: file)
        XCTAssertNotNil(WidgetSnapshot.read(from: file))
        composition.widgetSnapshots.publish(budget: .foreground)
        await composition.widgetSnapshots.waitForCovers()
        XCTAssertEqual(try Data(contentsOf: file), first)
    }

    /// Restoring only works if it happens before any store reads its file.
    func testAStagedBackupIsInTheLibraryOfTheNextLaunch() throws {
        let service = LibraryBackupService(directory: directory, defaults: defaults)
        var backup = service.make()
        let item = LibraryItem(id: "m1", title: "Restored", coverURL: nil, sourceId: "fixture")
        backup.settings["library.items"] = .data(try JSONEncoder().encode([item]))
        try service.stage(backup)
        XCTAssertTrue(service.hasStagedRestore)

        let composition = makeComposition()
        XCTAssertEqual(composition.library.items.map(\.title), ["Restored"])
        XCTAssertFalse(composition.backup.isRestoreWaiting)
        XCTAssertNotNil(composition.backup.previous)
    }

    func testWatchedFolderGraphKeepsCopiesAndRecordsNoAnalytics() async throws {
        let local = LocalLibraryStore(root: directory.appendingPathComponent("LocalLibrary"))
        let registry = SourceRegistry(sources: [LocalSource(store: local)], defaults: defaults)
        let composition = AppComposition(defaults: defaults, directory: directory, registry: registry)
        composition.analyticsConsent.accept()
        let before = composition.analytics.events.count
        let importer = LocalImportViewModel(announce: { _ in })
        importer.configure(registry: registry, library: composition.library, works: composition.works,
            readingModes: composition.readingModes)
        let folder = directory.appendingPathComponent("Comics")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try LocalTestZip.write([("001.png", LocalTestZip.png)], to: folder.appendingPathComponent("Book.cbz"))
        // A bookmark produced by the fixture adapter bypasses Files permission only.
        let coordinator = composition.makeLocalFolderCoordinator(importer: importer, initiallyInBackground: false,
            access: CompositionFolderAccess(url: folder))
        await coordinator.choose(folder)
        await coordinator.confirmImports()
        let recordCount = await local.allRecords().count
        XCTAssertEqual(recordCount, 1)
        coordinator.stopWatching()
        await coordinator.waitUntilIdle()
        let keptCount = await local.allRecords().count
        XCTAssertEqual(keptCount, 1)
        XCTAssertEqual(composition.analytics.events.count, before)
    }

    func testDeletingMissingCopyClearsCountButKeepsReturningFileSuppressed() async throws {
        let local = LocalLibraryStore(root: directory.appendingPathComponent("LocalLibrary"))
        let registry = SourceRegistry(sources: [LocalSource(store: local)], defaults: defaults)
        let composition = AppComposition(defaults: defaults, directory: directory, registry: registry)
        let importer = LocalImportViewModel(announce: { _ in })
        let folder = directory.appendingPathComponent("Comics")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("Book.cbz")
        try LocalTestZip.write([("001.png", LocalTestZip.png)], to: file)
        let bytes = try Data(contentsOf: file)
        let coordinator = composition.makeLocalFolderCoordinator(importer: importer, initiallyInBackground: false,
            access: CompositionFolderAccess(url: folder))
        await coordinator.choose(folder)
        await coordinator.confirmImports()
        let entry = try XCTUnwrap(coordinator.folder?.entries.first)
        let id = try XCTUnwrap(entry.itemId)
        try FileManager.default.removeItem(at: file)
        coordinator.scan(.reader)
        await coordinator.waitUntilIdle()
        XCTAssertEqual(coordinator.missingCount, 1)
        try await coordinator.deleteImportedCopy(itemId: id)
        XCTAssertEqual(coordinator.missingCount, 0)
        XCTAssertEqual(coordinator.folder?.entries.first?.itemId, id)
        XCTAssertEqual(coordinator.folder?.entries.count, 1)
        try bytes.write(to: file)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: TimeInterval(entry.modifiedAt))],
            ofItemAtPath: file.path)
        coordinator.scan(.foreground)
        await coordinator.waitUntilIdle()
        let copies = await local.allRecords()
        XCTAssertTrue(copies.isEmpty)
    }

    func testNoAnalyticsHostBuildsNoUploader() {
        XCTAssertNil(makeComposition().analyticsUploader)
    }

    func testComposedLocalMatcherRejectsUnavailableSourceAndRequestsQueue() {
        let resolver = MALEntityResolver(store: EntityResolutionStore(defaults: defaults),
                                         search: { _ in [] }, bridgeSearch: { _ in [] })
        let registry = SourceRegistry(sources: [LocalSource()], defaults: defaults)
        let composition = AppComposition(defaults: defaults, directory: directory,
                                         malResolver: resolver, registry: registry)
        let local = Manga(id: "local-item", sourceId: LocalSource.sourceID, title: "Local title",
                          description: "", status: "completed", year: nil, coverURL: nil,
                          malId: nil, altTitles: nil, contentRating: nil)
        let workID = composition.works.mint(from: local)
        XCTAssertNil(composition.queue.loopTask)
        let remote = Manga(id: "retired", sourceId: "disabled.source", title: "Remote",
                           description: "", status: "ongoing", year: nil, coverURL: nil,
                           malId: 88, altTitles: nil, contentRating: nil)
        XCTAssertEqual(composition.localMatching.confirm(localWorkID: workID,
                         ids: ExternalIDs(mal: 88, anilist: nil), remoteListing: remote),
                       .failed("That reading source is unavailable. Try again later."))
        XCTAssertNil(composition.localMatchStore.record(for: workID))
        XCTAssertNil(composition.queue.loopTask,
                     "a refused match must not wake the metadata queue")
        XCTAssertNil(composition.queue.loopTask,
                     "the queue must be asleep immediately before a valid confirmation")

        XCTAssertEqual(composition.localMatching.confirm(localWorkID: workID,
                         ids: ExternalIDs(mal: 89, anilist: nil), providerTitle: "Confirmed title"),
                       .confirmed(workID))
        XCTAssertNotNil(composition.queue.loopTask,
                        "the composed matcher should wake its app-owned metadata queue")
        composition.queue.stop()
    }

    func testNoAnalyticsHostBuildsNoCoOccurrence() {
        let composition = makeComposition()
        XCTAssertFalse(composition.coOccurrenceEnabled)
        let withHost = AppComposition(defaults: defaults, directory: directory,
                                      coOccurrenceDirectory: directory.appendingPathComponent("co"),
                                      analyticsTransport: URLSessionAnalyticsTransport(host: "analytics.example.test"))
        XCTAssertTrue(withHost.coOccurrenceEnabled)
    }

    func testWithdrawingConsentClearsCoOccurrenceCaches() async throws {
        let cacheDirectory = directory.appendingPathComponent("co-occurrence", isDirectory: true)
        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        try Data("table".utf8).write(to: cacheDirectory.appendingPathComponent("cooccurrence-v1.json"))
        try Data("pool".utf8).write(to: cacheDirectory.appendingPathComponent("cooccurrence-pool.json"))
        defaults.set(AnalyticsConsent.granted.rawValue, forKey: AnalyticsConsentStore.consentKey)
        // Only the consent store is held, as in the app: the composition itself is discarded.
        let consent = AppComposition(defaults: defaults, directory: directory,
                                     coOccurrenceDirectory: cacheDirectory, analyticsTransport: nil).analyticsConsent
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertTrue(FileManager.default.fileExists(atPath: cacheDirectory.appendingPathComponent("cooccurrence-v1.json").path))

        consent.setCollecting(false)
        try await Task.sleep(nanoseconds: 200_000_000)

        XCTAssertFalse(FileManager.default.fileExists(atPath: cacheDirectory.appendingPathComponent("cooccurrence-v1.json").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: cacheDirectory.appendingPathComponent("cooccurrence-pool.json").path))
        XCTAssertFalse(consent.isCollecting)
    }

    func testLaunchWithoutConsentClearsExistingCoOccurrenceCaches() async throws {
        let cacheDirectory = directory.appendingPathComponent("co-occurrence", isDirectory: true)
        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        try Data("table".utf8).write(to: cacheDirectory.appendingPathComponent("cooccurrence-v1.json"))
        try Data("pool".utf8).write(to: cacheDirectory.appendingPathComponent("cooccurrence-pool.json"))

        _ = AppComposition(defaults: defaults, directory: directory,
                           coOccurrenceDirectory: cacheDirectory, analyticsTransport: nil)
        try await Task.sleep(nanoseconds: 50_000_000)

        XCTAssertFalse(FileManager.default.fileExists(atPath: cacheDirectory.appendingPathComponent("cooccurrence-v1.json").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: cacheDirectory.appendingPathComponent("cooccurrence-pool.json").path))
    }

    /// ADR-0003 Amendment 9, design §4: the composition owns the image cache, and its
    /// reporter sends through the graph's one rate-limiter registry. A view reaching for
    /// `ImageCache.shared` instead would load with no reporter at all.
    func testImageCacheIsOwnedByTheCompositionAndReportsThroughItsRegistry() {
        let composition = makeComposition()

        XCTAssertFalse(composition.imageCache === ImageCache.shared)
        XCTAssertTrue(composition.imageLoadReporter.rateLimiters === composition.hostRateLimiters)
        XCTAssertTrue((composition.imageCache.reporter as? ImageLoadReporter) === composition.imageLoadReporter)
    }

    func testUpdateSubsystemObjectsAreSharedInstances() {
        let composition = makeComposition()

        XCTAssertTrue(composition.updates === composition.updates)
        XCTAssertTrue(composition.refresh === composition.refresh)
        XCTAssertTrue(composition.notifier === composition.notifier)
        XCTAssertTrue(composition.scheduler === composition.scheduler)
    }

    func testGraphRegistryContainsLocalSource() {
        let composition = makeComposition()
        XCTAssertNotNil(composition.registry.source(id: LocalSource.sourceID))
        XCTAssertFalse(composition.registry.visibleSources(includeAdult: true)
            .contains { $0.id == LocalSource.sourceID })
    }

    func testUnreadableExtensionStorageIsQuarantinedAndSurfaced() throws {
        let original = Data("{ definitely not valid JSON".utf8)
        try original.write(to: directory.appendingPathComponent("extension-storage.json"))

        let composition = makeComposition()

        XCTAssertNil(composition.extensions)
        XCTAssertEqual(composition.extensionStorageError,
                       "Installed Sources could not be read. Nothing was removed.")
        let quarantined = try FileManager.default.contentsOfDirectory(at: directory,
                                                                        includingPropertiesForKeys: nil)
            .first { $0.lastPathComponent.hasPrefix("extension-storage.json.corrupt-") }
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(quarantined)), original)
    }

    /// Reads a manga from a scraping source under an opaque id, so nothing can tag it —
    /// the untaggable case, minted through the app's own commitment path rather than
    /// inserted into `WorkStore` directly.
    private func untaggedRead(_ composition: AppComposition, _ id: String) {
        composition.history.record(
            manga: Manga(id: id, sourceId: "weebcentral", title: "Title \(id)",
                         description: "", status: "ongoing", year: nil, coverURL: nil, malId: nil),
            chapter: Chapter(id: "c-\(id)", number: "1", title: nil),
            position: ReadingPosition(page: 9),
            pageCount: 10)
    }

    /// The wiring claim, in the only form that can fail: the engine's rail state has to
    /// *change* when the queue's attempt memory changes. One instance is passed to both
    /// `MetadataUpgradeQueue(memory:)` and `RecommendationEngine(tagBlocked:)`, and if that
    /// ever stops being true this test is what says so.
    ///
    /// Both halves matter. The first proves `tagBlocked` is not wired to a constant `true`
    /// (which would make the second pass for the wrong reason); the second proves the
    /// engine is reading *this* memory rather than a private one of its own.
    func testRailStateFollowsTheQueuesAttemptMemory() async throws {
        let composition = makeComposition()
        for i in 1...3 { untaggedRead(composition, "m\(i)") }

        await composition.engine.refresh()
        XCTAssertEqual(composition.engine.railState, .needMoreReading(tagged: 0, needed: 3),
                       "with nothing recorded, untagged Works are still in play")

        // Exactly what the drain writes when MyAnimeList returns no confident match.
        for id in composition.works.allWorkIds() {
            guard let work = composition.works.work(id) else { continue }
            composition.attempts.record(.unmatched(knownTitlesCount: work.knownTitles.count),
                                        for: work.id)
        }

        await composition.engine.refresh()
        XCTAssertEqual(composition.engine.railState, .noTaggableSignal,
                       "the rail must see the drain's own records, not a memory of its own")
    }

    /// ADR-0007: the commitment paths mint into one `WorkStore`. Reading a title has to be
    /// visible to the store the engine and the queue were handed, or the Works minted by
    /// reading would be invisible to everything that consumes them.
    func testCommitmentPathsMintIntoTheSharedWorkStore() {
        let composition = makeComposition()
        XCTAssertTrue(composition.works.allWorkIds().isEmpty)

        untaggedRead(composition, "m1")

        XCTAssertEqual(composition.works.allWorkIds().count, 1,
                       "reading must mint into the WorkStore the composition shares")
    }

    // MARK: - MyAnimeList progress

    /// A signed-in account, assembled the way a relaunch assembles one: a cached profile in
    /// the isolated defaults and a credential in an in-memory Keychain stand-in. No network
    /// and no web sheet — the sign-in flow has its own suite.
    private func signedInComposition(userID: Int = 7, registry: SourceRegistry? = nil) -> AppComposition {
        let dataStore = MALInMemoryCredentialDataStore()
        let credentials = MALCredentialStore(
            dataStore: dataStore,
            markerStore: MALInMemoryInstallationMarkerStore(marker: "installation-1"))
        try? credentials.save(MALStoredCredential(
            tokenType: "Bearer", accessToken: "access", refreshToken: "refresh",
            expiresAt: Date().addingTimeInterval(3_600), malUserID: userID))
        let profile = MALUserIdentity(id: userID, name: "reader", pictureURL: nil)
        MALUserDefaultsAccountPreferenceStore(defaults: defaults).save(
            MALAccountPreferences(profile: profile,
                                  syncEnabled: true,
                                  automaticallyAddsTitles: true))

        let composition = AppComposition(
            defaults: defaults,
            directory: directory,
            malCredentials: credentials,
            anilist: AniListAPI(transport: { _ in
                (Self.anilistMediaJSON,
                 HTTPURLResponse(url: AniListAPI.endpoint, statusCode: 200,
                                 httpVersion: nil, headerFields: nil)!)
            }),
            malResolver: MALEntityResolver(
                store: EntityResolutionStore(defaults: defaults),
                search: { title in [MALCandidate(malId: 121_496, titles: [title])] },
                bridgeSearch: MALEntityResolver.noBridge),
            registry: registry)
        composition.account.restore()
        return composition
    }

    private static let anilistMediaJSON = Data("""
    {"data":{"Media":{
      "id":105398, "idMal":121496,
      "title":{"romaji":"Na Honjaman Level Up","english":"Solo Leveling","native":null},
      "synonyms":[], "genres":["Action"], "tags":[{"name":"Dungeon","rank":95}],
      "status":"FINISHED", "chapters":201
    }}}
    """.utf8)

    private func completeRead(_ composition: AppComposition, _ manga: Manga) {
        composition.history.record(manga: manga,
                                  chapter: Chapter(id: "c-\(manga.id)", number: "12", title: nil),
                                  position: ReadingPosition(page: 9),
                                  pageCount: 10)
    }

    /// The reader path reaching the outbox: `HistoryStore`'s completion sink has to be the
    /// coordinator the composition built, or a finished chapter is simply never queued.
    func testACompletedChapterReachesTheMALOutboxThroughTheCompositionsCoordinator() {
        let composition = signedInComposition()

        completeRead(composition, Manga(id: "md-1", sourceId: "mangadex", title: "Solo Leveling",
                                        description: "", status: "ongoing", year: nil,
                                        coverURL: nil, malId: 121_496))

        XCTAssertEqual(composition.malOutbox.summary(userID: 7).pending, 1)
        XCTAssertEqual(composition.malOutbox.nextEligible(userID: 7, at: Date())?.mangaID,
                       121_496)
    }

    func testCompletionReachesBothSinks() {
        let source = AppCompositionAnalyticsSource()
        let composition = signedInComposition(registry: SourceRegistry(sources: [source]))
        composition.analyticsConsent.accept()

        completeRead(composition, Manga(id: "md-analytics", sourceId: source.id, title: "Analytics",
                                        description: "", status: "ongoing", year: nil,
                                        coverURL: nil, malId: 121_496))

        XCTAssertEqual(composition.malOutbox.summary(userID: 7).pending, 1)
        XCTAssertEqual(composition.analytics.events.filter { $0.event.name == "chapter_completed" }.count, 1)
    }

    /// The save, unsave and feedback hooks must reach the recorder the composition built, not
    /// only a recorder wired by hand in a unit test.
    func testCompositionWiresSaveUnsaveAndFeedbackToTheRecorder() {
        let source = AppCompositionAnalyticsSource()
        let composition = AppComposition(defaults: defaults, directory: directory,
                                         registry: SourceRegistry(sources: [source]))
        composition.analyticsConsent.accept()
        let manga = Manga(id: "md-wired", sourceId: source.id, title: "Wired", description: "",
                          status: "ongoing", year: nil, coverURL: nil, malId: 21)

        composition.library.toggle(manga)
        composition.library.toggle(manga)
        composition.engine.markNotInterested(manga)

        let names = composition.analytics.events.map(\.event.name)
        XCTAssertEqual(names.filter { $0 == "work_saved" }.count, 1)
        XCTAssertEqual(names.filter { $0 == "work_unsaved" }.count, 1)
        XCTAssertEqual(names.filter { $0 == "rec_not_interested" }.count, 1)
    }

    /// The whole promotion chain in one, which is the only place it exists: a chapter
    /// finished before the Work has a MAL id waits deferred, the upgrade queue learns the
    /// id, and its metadata signal has to be wired to the same coordinator for that waiting
    /// progress to become sendable.
    func testProgressDeferredForAnUnresolvedWorkIsPromotedWhenTheQueueLearnsItsMALID() async {
        let composition = signedInComposition()

        completeRead(composition, Manga(id: "md-1", sourceId: "mangadex", title: "Solo Leveling",
                                        description: "", status: "ongoing", year: nil,
                                        coverURL: nil, malId: nil))
        XCTAssertEqual(composition.malOutbox.summary(userID: 7).deferred, 1,
                       "with no MAL id there is nothing to enqueue against yet")

        _ = await composition.queue.drainOnce(now: Date())

        XCTAssertEqual(composition.malOutbox.summary(userID: 7).deferred, 0)
        XCTAssertEqual(composition.malOutbox.nextEligible(userID: 7, at: Date())?.mangaID,
                       121_496)
    }

    /// Signed out, the same reading records nothing for MAL. Worth its own test because the
    /// composition is where the account object could accidentally be a fresh, never-restored
    /// store that reports somebody as signed in.
    func testASignedOutCompositionQueuesNoMALProgress() {
        let composition = makeComposition()

        completeRead(composition, Manga(id: "md-1", sourceId: "mangadex", title: "Solo Leveling",
                                        description: "", status: "ongoing", year: nil,
                                        coverURL: nil, malId: 121_496))

        XCTAssertEqual(composition.malOutbox.summary(userID: 7).pending, 0)
        XCTAssertEqual(composition.malOutbox.summary(userID: 7).deferred, 0)
    }

    // MARK: - Update notifications (ADR-0021)

    private func updatesComposition(_ source: GrowingSource) -> AppComposition {
        AppComposition(defaults: defaults, directory: directory,
                       registry: SourceRegistry(sources: [source], defaults: defaults))
    }

    private func savedManga(_ id: String, malId: Int? = nil) -> Manga {
        Manga(id: id, sourceId: GrowingSource.sourceID, title: id, description: "",
              status: "ongoing", year: nil, coverURL: nil, malId: malId)
    }

    /// #342: "Removing the Work from Library deletes that notification state" (ADR-0021).
    func testUnsavingAWorkForgetsItsUpdateStateAndALaterRefreshEmitsNothing() async throws {
        let source = GrowingSource(["series": ["1"]])
        let composition = updatesComposition(source)
        let manga = savedManga("series")
        composition.library.toggle(manga)
        let workId = try XCTUnwrap(composition.works.workId(for: ListingKey(manga)))
        let baseline = await composition.refresh.run(budget: .foreground)
        XCTAssertTrue(baseline.isEmpty)
        XCTAssertNotNil(composition.updates.state(for: workId))

        composition.library.toggle(manga)
        source.set(["1", "2"], for: "series")
        let events = await composition.refresh.run(budget: .foreground)

        XCTAssertTrue(events.isEmpty)
        XCTAssertNil(composition.updates.state(for: workId))
    }

    /// #342: "re-adding it establishes a fresh baseline" (ADR-0021).
    func testResavingAWorkEstablishesAFreshBaseline() async {
        let source = GrowingSource(["series": ["1"]])
        let composition = updatesComposition(source)
        let manga = savedManga("series")
        composition.library.toggle(manga)
        _ = await composition.refresh.run(budget: .foreground)
        composition.library.toggle(manga)
        source.set(["1", "2"], for: "series")

        composition.library.toggle(manga)
        let rebaseline = await composition.refresh.run(budget: .foreground)
        source.set(["1", "2", "3"], for: "series")
        let afterBaseline = await composition.refresh.run(budget: .foreground)

        XCTAssertTrue(rebaseline.isEmpty, "the first refresh after re-saving is a baseline")
        XCTAssertEqual(afterBaseline.map(\.newChapterCount), [1])
    }

    /// #342: every way a Work's last Library item can go forgets it, and removing one of
    /// two saved Listings of the same Work forgets nothing.
    func testEveryLibraryRemovalPathForgetsTheWorkOnlyWhenItsLastItemGoes() throws {
        let composition = updatesComposition(GrowingSource([:]))
        let library = composition.library
        func seeded(_ manga: Manga) throws -> WorkID {
            let workId = try XCTUnwrap(composition.works.workId(for: ListingKey(manga)))
            _ = composition.updates.absorb(workId: workId, listing: ListingKey(manga),
                                           rawNumbers: ["1"], now: Date())
            return workId
        }

        let viaCollection = savedManga("via-collection")
        library.toggle(viaCollection)
        let collectionWork = try seeded(viaCollection)
        library.toggleCollection(for: viaCollection, collectionId: LibraryCollection.readingID)
        XCTAssertNil(composition.updates.state(for: collectionWork), "toggleCollection")

        let viaSet = savedManga("via-set")
        library.toggle(viaSet)
        let setWork = try seeded(viaSet)
        library.setCollections(for: viaSet, collectionIds: [])
        XCTAssertNil(composition.updates.state(for: setWork), "setCollections")

        library.addCustomCollection(name: "Shelf")
        let shelf = try XCTUnwrap(library.collections.first { $0.name == "Shelf" })
        let viaDelete = savedManga("via-delete")
        library.setCollections(for: viaDelete, collectionIds: [shelf.id])
        let deleteWork = try seeded(viaDelete)
        library.deleteCustomCollection(id: shelf.id)
        XCTAssertNil(composition.updates.state(for: deleteWork), "deleteCustomCollection")

        let first = savedManga("first-copy", malId: 42)
        let second = savedManga("second-copy", malId: 42)
        library.toggle(first)
        library.toggle(second)
        let sharedWork = try seeded(first)
        XCTAssertEqual(composition.works.workId(for: ListingKey(second)), sharedWork)
        library.toggle(first)
        XCTAssertNotNil(composition.updates.state(for: sharedWork),
                        "the Work is still saved through its other Listing")
        library.toggle(second)
        XCTAssertNil(composition.updates.state(for: sharedWork))
    }

    /// #356: the composed Library's first save reaches the explainer, and continuing asks the
    /// system once. This is the wiring that was missing: the request existed, with no caller.
    func testAFirstSaveInTheComposedGraphPresentsTheExplainerAndContinuingAsksOnce() async {
        let center = PromptTestNotificationCenter()
        let composition = AppComposition(defaults: defaults, directory: directory,
                                         notifications: center)
        XCTAssertFalse(composition.notificationPrompt.isPresented)

        composition.library.toggle(savedManga("first"))

        let presented = await waitUntil { composition.notificationPrompt.isPresented }
        XCTAssertTrue(presented, "the first save should present the explainer")
        composition.notificationPrompt.continueToAuthorization()
        let asked = await waitUntil { center.authorizationRequests == 1 }
        XCTAssertTrue(asked, "continuing should request authorization exactly once")
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async -> Bool {
        for _ in 0..<200 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }

    /// #343: the composed notifier's `openWork` reaches the navigation sink the UI observes.
    func testANotificationResponseReachesTheWorkNavigator() throws {
        let composition = makeComposition()
        let manga = savedManga("tapped")
        composition.library.toggle(manga)
        let workId = try XCTUnwrap(composition.works.workId(for: ListingKey(manga)))
        XCTAssertNil(composition.workNavigator.requestedWork)

        composition.notifier.handleResponse(
            userInfo: [UpdateNotifier.workIdUserInfoKey: workId.raw.uuidString])

        XCTAssertEqual(composition.workNavigator.requestedWork, workId)
    }

    /// #343: the delegate set at launch forwards a tapped notification's payload to the
    /// composed notifier, and so to the navigator.
    func testTheNotificationDelegateRoutesAResponseThroughTheComposedNotifier() throws {
        let composition = makeComposition()
        let manga = savedManga("tapped")
        composition.library.toggle(manga)
        let workId = try XCTUnwrap(composition.works.workId(for: ListingKey(manga)))

        composition.notificationDelegate.receive(
            userInfo: [UpdateNotifier.workIdUserInfoKey: workId.raw.uuidString])

        XCTAssertEqual(composition.workNavigator.requestedWork, workId)
    }

    func testNotificationActionSurvivesWithOnlyTheDelegateHeld() async throws {
        var delegate: UpdateNotificationDelegate!
        var workID: WorkID!
        do {
            let composition = makeComposition()
            let manga = savedManga("delegate-lifetime")
            composition.library.toggle(manga)
            workID = try XCTUnwrap(composition.works.workId(for: ListingKey(manga)))
            composition.updates.absorb(workId: workID,
                                       listing: ListingKey(manga), rawNumbers: ["1"], now: Date())
            composition.updates.flush()
            delegate = composition.notificationDelegate
        }

        var completed = false
        delegate.receive(actionIdentifier: UpdateNotifier.muteActionIdentifier,
                          userInfo: [UpdateNotifier.workIdUserInfoKey: workID.raw.uuidString]) {
            completed = true
        }
        let didComplete = await waitUntil { completed }
        XCTAssertTrue(didComplete)
        let fresh = UpdateStateStore(directory: directory,
                                     works: WorkStore(directory: directory))
        XCTAssertTrue(fresh.state(for: workID)?.isMuted == true)
    }

    /// AC 8: a cold launch builds a fresh graph over persisted stores; the action must reach
    /// that graph's fulfillment, registry and stores, and its effect must be on disk before
    /// completion, because the system can end the process right after.
    func testColdNotificationActionUsesComposedGraph() async throws {
        let manga = savedManga("cold-action")
        let source = GrowingSource(["cold-action": ["1", "2", "3"]])
        let workID: WorkID
        do {
            let first = updatesComposition(source)
            first.library.toggle(manga)
            workID = try XCTUnwrap(first.works.workId(for: ListingKey(manga)))
            _ = first.updates.absorb(workId: workID, listing: ListingKey(manga), rawNumbers: ["1"])
            _ = first.updates.absorb(workId: workID, listing: ListingKey(manga), rawNumbers: ["1", "2", "3"])
            first.updates.flush()
            first.history.flush()
            first.works.flush()
        }
        do {
            let second = updatesComposition(source)
            var completed = false
            second.notificationDelegate.receive(
                actionIdentifier: UpdateNotifier.markReadActionIdentifier,
                userInfo: [UpdateNotifier.workIdUserInfoKey: workID.raw.uuidString,
                           UpdateNotifier.discoveredOrdinalsUserInfoKey: ["2"]]) { completed = true }
            let completedInTime = await waitUntil { completed }
            XCTAssertTrue(completedInTime)
            // No flush here on purpose: the handler must have flushed before completing.
        }
        let third = updatesComposition(source)
        let chapters = try await source.chapters(mangaId: "cold-action")
        XCTAssertTrue(third.history.isRead(chapters[1], in: manga), "chapter 2 is read on disk")
        XCTAssertFalse(third.history.isRead(chapters[2], in: manga), "chapter 3 was not captured")
        XCTAssertEqual(third.updates.state(for: workID)?.newlyDiscovered, [ChapterOrdinal.parse("3")!])
    }

    /// #343: a notification posted by the foreground pass is shown while the app is open.
    func testForegroundNotificationsPresentAsBannerAndList() {
        XCTAssertEqual(UpdateNotificationDelegate.foregroundPresentationOptions, [.banner, .list])
    }
}

private struct AppCompositionAnalyticsSource: MangaSource {
    let id = "analytics-composition-test"
    let name = "Analytics Composition Test"

    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
    func mangaDetail(id: String) async throws -> MangaDetail {
        MangaDetail(description: "", authors: [], tags: [], contentRating: nil)
    }
    func chapters(mangaId: String) async throws -> [Chapter] { [] }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
}

/// A source whose chapter lists a test can grow between refresh runs.
private final class GrowingSource: MangaSource, @unchecked Sendable {
    static let sourceID = "growing"
    let id = sourceID
    let name = "Growing"
    private let lock = NSLock()
    private var chapterNumbers: [String: [String]]

    init(_ chapterNumbers: [String: [String]]) {
        self.chapterNumbers = chapterNumbers
    }

    func set(_ numbers: [String], for mangaId: String) {
        lock.withLock { chapterNumbers[mangaId] = numbers }
    }

    func chapters(mangaId: String) async throws -> [Chapter] {
        lock.withLock { chapterNumbers[mangaId] ?? [] }
            .map { Chapter(id: "\(mangaId)-\($0)", number: $0, title: nil) }
    }

    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
    func mangaDetail(id: String) async throws -> MangaDetail {
        MangaDetail(description: "", authors: [], tags: [], contentRating: nil)
    }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
}

/// Authorization not yet determined, counting requests. Nothing is ever delivered.
@MainActor
private final class PromptTestNotificationCenter: NotificationScheduling {
    var authorizationRequests = 0
    func authorizationStatus() async -> UNAuthorizationStatus {
        authorizationRequests == 0 ? .notDetermined : .authorized
    }
    func requestAuthorization() async -> Bool {
        authorizationRequests += 1
        return true
    }
    func add(_ request: UNNotificationRequest) async {}
    func removePending(withIdentifiers identifiers: [String]) {}
    func setCategories(_ categories: Set<UNNotificationCategory>) {}
}

extension AppCompositionTests {
    func testInjectedImageCacheRemainsTheGraphsCache() {
        let cache = ImageCache(directory: makeTestDirectory("RefererGraphCache"))
        let graph = AppComposition(defaults: makeTestDefaults("RefererGraphCache"),
                                   directory: makeTestDirectory("RefererGraphStores"),
                                   registry: SourceRegistry(sources: []), imageCache: cache, analyticsTransport: nil)
        XCTAssertTrue(graph.imageCache === cache)
    }
}

private struct CompositionFolderAccess: LocalFolderAccessing {
    let url: URL
    func makeBookmark(for url: URL) throws -> Data { Data() }
    func open(_ bookmark: Data) throws -> LocalFolderLease {
        LocalFolderLease(url: url, refreshedBookmark: nil, stop: {})
    }
}
