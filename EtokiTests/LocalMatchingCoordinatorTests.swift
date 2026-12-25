import XCTest
@testable import Etoki

private final class LocalMatchDelivery: MALProgressDelivering, @unchecked Sendable {
    func listStatus(mangaID: Int) async throws -> MALListStatus? { nil }
    func updateProgress(mangaID: Int, update: MALListStatusUpdate) async throws -> MALListStatus {
        MALListStatus(status: "reading", numChaptersRead: update.numChaptersRead)
    }
}

@MainActor private final class LocalMatchAccount: MALSyncAccount {
    var syncUserID: Int? = 7
    var syncEnabled = true
    var automaticallyAddsTitles = true
    func reauthorizationRequired() {}
    func syncActivityChanged(skipped: Int) {}
}

final class LocalMatchingCoordinatorTests: XCTestCase {
    @MainActor func testReadOnRouteReloadsExactHeldCopyAndInvalidatesWithoutWrites() async throws {
        let dir = makeTestDirectory("LocalMatchReadOnReload")
        let defaults = makeTestDefaults("LocalMatchReadOnReload")
        let works = WorkStore(directory: dir)
        let local = manga("local-original", source: LocalSource.sourceID)
        let original = works.mint(from: local)
        let remote = manga("chosen-copy", source: "chosen-source", mal: 991)
        let incumbent = works.mint(from: manga("incumbent", mal: 991))
        let matches = LocalMatchStore(directory: dir)
        let registry = SourceRegistry(sources: [ReadOnTestSource(id: "unrelated-source")], defaults: defaults)
        registry.setInstalledSources([ReadOnTestSource(id: remote.sourceId)])
        let coordinator = LocalMatchingCoordinator(works: works, matches: matches,
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir), works: works),
            sourceAvailable: { registry.source(id: $0) != nil }, metadataChanged: { _ in })

        XCTAssertEqual(coordinator.confirm(localWorkID: original, ids: ExternalIDs(mal: 991, anilist: nil),
                                           remoteListing: remote, combine: true), .confirmed(incumbent))
        works.flush()
        let restoredWorks = WorkStore(directory: dir)
        let restoredMatches = LocalMatchStore(directory: dir)
        let canonical = try XCTUnwrap(restoredWorks.workId(for: ListingKey(local)))
        XCTAssertEqual(canonical, incumbent)
        XCTAssertEqual(restoredWorks.canonicalWorkID(original), incumbent)
        XCTAssertEqual(restoredMatches.record(for: canonical)?.remoteListing, ListingKey(remote))
        let stateFiles = ["works.json", "local-matches.json"].map { dir.appendingPathComponent($0) }
        let before = try stateFiles.map { try Data(contentsOf: $0) }
        let route = try XCTUnwrap(LocalMatchReadingRoute(localManga: local, work: restoredWorks.work(canonical),
            record: restoredMatches.record(for: canonical), registry: registry))
        XCTAssertEqual(ListingKey(route.manga), ListingKey(remote))
        XCTAssertEqual(route.manga.title, local.title)
        XCTAssertEqual(route.manga.description, local.description)
        XCTAssertEqual(route.sourceName, "Read-on test source")
        let model = MangaDetailViewModel(manga: route.manga)
        model.adopt(registry: registry)
        await model.loadAsync()
        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(model.description, "Detail chosen-source/chosen-copy")
        XCTAssertEqual(model.chapters.map(\.id), ["chosen-source/chosen-copy/chapter"])
        restoredWorks.flush()
        XCTAssertEqual(try stateFiles.map { try Data(contentsOf: $0) }, before,
                       "Showing and opening a copy must not write Work or match state")

        registry.setInstalledSources([])
        XCTAssertNil(LocalMatchReadingRoute(localManga: local, work: restoredWorks.work(canonical),
            record: restoredMatches.record(for: canonical), registry: registry))
        registry.setInstalledSources([ReadOnTestSource(id: remote.sourceId)])
        XCTAssertEqual(restoredWorks.removeListing(ListingKey(remote), from: canonical, keepingReadState: true), .removed)
        XCTAssertNotNil(restoredMatches.record(for: canonical)?.remoteListing, "The stale record alone cannot authorize Read on")
        XCTAssertNil(LocalMatchReadingRoute(localManga: local, work: restoredWorks.work(canonical),
            record: restoredMatches.record(for: canonical), registry: registry))

        XCTAssertNil(coordinator.unmatch(workID: original))
        XCTAssertNil(LocalMatchReadingRoute(localManga: local, work: works.work(original),
            record: matches.record(for: incumbent), registry: registry))
    }

    @MainActor func testReadOnRequiresConfirmedRecordRemoteKeyAndCurrentWork() {
        let local = manga("local", source: LocalSource.sourceID)
        let key = ListingKey(sourceId: "chosen-source", mangaId: "chosen-copy")
        let work = Work(id: WorkID(), displayTitle: "Local title", knownTitles: [],
                        externalIds: ExternalIDs(), listings: [ListingKey(local), key])
        let registry = SourceRegistry(sources: [ReadOnTestSource(id: key.sourceId),
                                               ReadOnTestSource(id: LocalSource.sourceID)],
                                      defaults: makeTestDefaults("ReadOnGuard"))
        var record = LocalMatchRecord(localWorkID: work.id, status: .confirmed, remoteListing: key)
        XCTAssertNotNil(LocalMatchReadingRoute(localManga: local, work: work, record: record, registry: registry))
        for status in [LocalMatchStatus.unmatched, .rejected] {
            record.status = status
            XCTAssertNil(LocalMatchReadingRoute(localManga: local, work: work, record: record, registry: registry))
        }
        record.status = .confirmed
        XCTAssertNil(LocalMatchReadingRoute(localManga: local, work: work, record: nil, registry: registry))
        XCTAssertNil(LocalMatchReadingRoute(localManga: local, work: nil, record: record, registry: registry))
        XCTAssertNil(LocalMatchReadingRoute(localManga: local.relisted(as: key), work: work, record: record, registry: registry))
        record.remoteListing = nil
        XCTAssertNil(LocalMatchReadingRoute(localManga: local, work: work, record: record, registry: registry))
        record.remoteListing = ListingKey(local)
        XCTAssertNil(LocalMatchReadingRoute(localManga: local, work: work, record: record, registry: registry))
    }

    @MainActor func testRetainedIncumbentMALRefusesUnownedCandidateWithoutChangingState() throws {
        try assertRetainedIncumbentMALRefusal(candidateOwned: false)
    }

    @MainActor func testRetainedIncumbentMALRefusesOwnedCandidateEvenWithCombineOverride() throws {
        try assertRetainedIncumbentMALRefusal(candidateOwned: true)
    }

    @MainActor private func assertRetainedIncumbentMALRefusal(candidateOwned: Bool) throws {
        let dir = makeTestDirectory(candidateOwned ? "LocalMatchRetainedOwnedRefusal" : "LocalMatchRetainedUnownedRefusal")
        let works = WorkStore(directory: dir)
        let originalMAL = candidateOwned ? 803 : 801
        let requestedMAL = originalMAL + 1
        let incumbent = works.mint(from: manga("incumbent-a", mal: originalMAL))
        let other = candidateOwned ? works.mint(from: manga("incumbent-b", source: "other", mal: requestedMAL)) : nil
        let localListing = manga("local", source: LocalSource.sourceID)
        let local = works.mint(from: localListing)
        let oldRemote = manga("old-remote", source: "remote")
        let newRemote = manga("new-remote", source: "new-remote")
        let store = LocalMatchStore(directory: dir)
        let outbox = MALProgressOutbox(directory: dir)
        var notifications = 0
        var metadataRequests = 0
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: outbox, works: works),
            metadataChanged: { _ in notifications += 1 }, requestMetadata: { _ in metadataRequests += 1 })
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: originalMAL, anilist: nil),
                                           remoteListing: oldRemote, combine: true), .confirmed(incumbent))
        let previous = try XCTUnwrap(store.record(for: incumbent))
        XCTAssertNil(previous.introducedMalID)
        try outbox.enqueue(userID: 7, mangaID: originalMAL, desiredProgress: 4,
                           completedAt: Date(timeIntervalSince1970: 1), workID: local)
        try outbox.defer(userID: 7, workID: local, desiredProgress: 5, completedAt: Date(timeIntervalSince1970: 2))
        try outbox.enqueue(userID: 7, mangaID: originalMAL + 1000, desiredProgress: 3,
                           completedAt: Date(timeIntervalSince1970: 3), workID: incumbent)
        try outbox.enqueue(userID: 8, mangaID: originalMAL, desiredProgress: 2,
                           completedAt: Date(timeIntervalSince1970: 4), workID: local)
        works.flush()
        let before = try persistedMatchingState(at: dir)
        let expectedSummary = outbox.summary(userID: 7)
        let requestedIDs = ExternalIDs(mal: requestedMAL, anilist: nil)
        let ownership = coordinator.listingOwnership(localWorkID: local, ids: requestedIDs, candidate: newRemote)
        XCTAssertNotEqual(ownership, .linkable)
        XCTAssertNotEqual(ownership, .alreadyLinked)
        XCTAssertFalse(works.canConfirmExternalIds(requestedIDs, on: incumbent, linking: newRemote))
        let refusal = "This title already uses a different MyAnimeList entry. Its current match has been kept."

        for combine in [false, true] {
            XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: requestedIDs,
                                               remoteListing: newRemote, combine: combine), .failed(refusal))
            works.flush()
            XCTAssertEqual(try persistedMatchingState(at: dir), before)
            let restoredWorks = WorkStore(directory: dir)
            XCTAssertEqual(restoredWorks.canonicalWorkID(local), incumbent)
            XCTAssertEqual(restoredWorks.work(incumbent)?.externalIds.mal, originalMAL)
            XCTAssertEqual(restoredWorks.workId(externalId: ExternalIDs(mal: originalMAL, anilist: nil)), incumbent)
            XCTAssertEqual(restoredWorks.workId(externalId: requestedIDs), other)
            XCTAssertEqual(restoredWorks.workId(for: ListingKey(localListing)), incumbent)
            XCTAssertEqual(restoredWorks.workId(for: ListingKey(oldRemote)), incumbent)
            XCTAssertNil(restoredWorks.workId(for: ListingKey(newRemote)))
            XCTAssertEqual(LocalMatchStore(directory: dir).record(for: incumbent), previous)
            let restoredOutbox = MALProgressOutbox(directory: dir)
            XCTAssertEqual(restoredOutbox.summary(userID: 7), expectedSummary)
            XCTAssertEqual(restoredOutbox.summary(userID: 8).pending, 1)
            XCTAssertEqual(restoredOutbox.nextEligible(userID: 7, at: .distantFuture)?.workID, local)
            XCTAssertEqual(notifications, 1)
            XCTAssertEqual(metadataRequests, 1)
        }
    }

    @MainActor func testChangeMatchFindsIncumbentAfterRemovingOldIdentity() throws {
        let dir = makeTestDirectory("LocalMatchProjectedIncumbent")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let incumbent = works.mint(from: manga("incumbent"))
        _ = works.setExternalIds(ExternalIDs(mal: nil, anilist: 701), on: incumbent)
        let store = LocalMatchStore(directory: dir)
        let outbox = MALProgressOutbox(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: outbox, works: works), metadataChanged: { _ in })
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 601, anilist: nil)), .confirmed(local))
        try outbox.enqueue(userID: 7, mangaID: 601, desiredProgress: 3, completedAt: Date(), workID: local)
        works.flush()
        let before = try persistedMatchingState(at: dir)

        guard case .combineRequired(let owner, _) = coordinator.confirm(localWorkID: local,
            ids: ExternalIDs(mal: 601, anilist: 701)) else { return XCTFail("expected Combine before changing identity") }

        XCTAssertEqual(owner, incumbent)
        works.flush()
        XCTAssertEqual(try persistedMatchingState(at: dir), before)
        XCTAssertEqual(works.canonicalWorkID(local), local)
    }

    @MainActor func testChangeMatchToIncumbentReplacesIntroducedIDsAndIndexes() {
        let dir = makeTestDirectory("LocalMatchReplaceIndexedIDs")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let incumbent = works.mint(from: manga("incumbent", mal: 603))
        _ = works.setExternalIds(ExternalIDs(mal: nil, anilist: 703), on: incumbent)
        let store = LocalMatchStore(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir), works: works), metadataChanged: { _ in })
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 602, anilist: 702)), .confirmed(local))

        XCTAssertEqual(coordinator.confirm(localWorkID: local,
            ids: ExternalIDs(mal: 603, anilist: 703), combine: true), .confirmed(incumbent))
        XCTAssertEqual(works.work(local)?.externalIds, ExternalIDs(mal: 603, anilist: 703))
        XCTAssertNil(works.workId(externalId: ExternalIDs(mal: 602, anilist: nil)))
        XCTAssertNil(works.workId(externalId: ExternalIDs(mal: nil, anilist: 702)))
        works.flush()
        let restored = WorkStore(directory: dir)
        XCTAssertEqual(restored.canonicalWorkID(local), incumbent)
        XCTAssertEqual(restored.work(local)?.externalIds, works.work(local)?.externalIds)
        XCTAssertNil(restored.workId(externalId: ExternalIDs(mal: 602, anilist: 702)))
        XCTAssertNil(coordinator.unmatch(workID: local))
        XCTAssertEqual(works.work(incumbent)?.externalIds, ExternalIDs(mal: 603, anilist: 703))
    }

    /// AniList's number is learned later, from the match. It is as wrong as the match was.
    @MainActor func testUnmatchingAlsoForgetsTheAniListEntryLearnedFromTheMatch() {
        let dir = makeTestDirectory("LocalMatchLearnedAniList")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let coordinator = LocalMatchingCoordinator(works: works, matches: LocalMatchStore(directory: dir),
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir), works: works), metadataChanged: { _ in })
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 602, anilist: nil)), .confirmed(local))
        works.apply(AniListWork(anilistId: 702, malId: 602, knownTitles: [], genres: ["Drama"], tags: [],
                                publicationStatus: .unknown, chapterTotal: nil), to: local)
        XCTAssertEqual(works.work(local)?.externalIds, ExternalIDs(mal: 602, anilist: 702))
        XCTAssertNil(coordinator.unmatch(workID: local))
        XCTAssertEqual(works.work(local)?.externalIds, ExternalIDs())
    }

    @MainActor func testChangeMatchPreflightProjectsRemovalOfPreviousListing() {
        let dir = makeTestDirectory("LocalMatchProjectedListingRemoval")
        let works = WorkStore(directory: dir)
        let localListing = manga("local", source: LocalSource.sourceID)
        let local = works.mint(from: localListing)
        let incumbent = works.mint(from: manga("incumbent", mal: 605))
        let remote = manga("remote", source: "remote")
        XCTAssertEqual(works.linkListing(remote, to: incumbent), .added)
        XCTAssertEqual(works.removeListing(ListingKey(remote), from: incumbent, keepingReadState: true), .removed)
        let store = LocalMatchStore(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir), works: works), metadataChanged: { _ in })
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 604, anilist: nil),
                                           remoteListing: remote), .confirmed(local))

        XCTAssertEqual(coordinator.confirm(localWorkID: local,
            ids: ExternalIDs(mal: 605, anilist: nil), combine: true), .confirmed(incumbent))
        XCTAssertEqual(works.work(local)?.id, incumbent)
        XCTAssertTrue(works.work(incumbent)?.listings.contains(ListingKey(localListing)) == true)
        XCTAssertFalse(works.work(incumbent)?.listings.contains(ListingKey(remote)) == true)
        XCTAssertTrue(works.retiredListings(of: incumbent).contains(ListingKey(remote)))
        XCTAssertNil(store.record(for: incumbent)?.remoteListing)
    }

    @MainActor func testSameRemoteListingReconfirmationRestoresLinkAndUnmatchProvenance() {
        let dir = makeTestDirectory("LocalMatchSameRemoteRelink")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let remote = manga("remote", source: "remote")
        let store = LocalMatchStore(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir), works: works), metadataChanged: { _ in })
        let ids = ExternalIDs(mal: 606, anilist: 706)
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ids, remoteListing: remote), .confirmed(local))
        XCTAssertEqual(coordinator.listingOwnership(localWorkID: local, ids: ids, candidate: remote), .alreadyLinked)
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ids, remoteListing: remote), .confirmed(local))
        XCTAssertEqual(store.record(for: local)?.remoteListing, ListingKey(remote))
        XCTAssertEqual(store.record(for: local)?.introducedAniListID, 706)
        XCTAssertFalse(works.retiredListings(of: local).contains(ListingKey(remote)))
        works.flush()
        XCTAssertEqual(LocalMatchStore(directory: dir).record(for: local), store.record(for: local))
        XCTAssertNil(coordinator.unmatch(workID: local))
        XCTAssertNil(works.workId(for: ListingKey(remote)))
        XCTAssertNil(works.workId(externalId: ids))
        XCTAssertEqual(works.work(local)?.externalIds, ExternalIDs(mal: nil, anilist: nil))
    }

    @MainActor func testReconfirmAfterCombinePreservesOriginalProgressAttributionAcrossReload() throws {
        let dir = makeTestDirectory("LocalMatchReconfirmMergedAttribution")
        let works = WorkStore(directory: dir)
        let incumbent = works.mint(from: manga("incumbent", mal: 607))
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let outbox = MALProgressOutbox(directory: dir)
        let store = LocalMatchStore(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: outbox, works: works), metadataChanged: { _ in })
        let ids = ExternalIDs(mal: 607, anilist: nil)
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ids, combine: true), .confirmed(incumbent))
        try outbox.enqueue(userID: 7, mangaID: 608, desiredProgress: 2, completedAt: Date(), workID: incumbent)
        try outbox.enqueue(userID: 7, mangaID: 607, desiredProgress: 3, completedAt: Date(), workID: local)
        XCTAssertEqual(coordinator.confirm(localWorkID: incumbent, ids: ids), .confirmed(incumbent))
        XCTAssertEqual(store.record(for: incumbent)?.originalLocalWorkID, local)
        XCTAssertEqual(outbox.summary(userID: 7).pending, 1)
        try outbox.enqueue(userID: 7, mangaID: 607, desiredProgress: 4, completedAt: Date(), workID: local)
        try outbox.defer(userID: 7, workID: local, desiredProgress: 5, completedAt: Date())
        works.flush()

        let restoredWorks = WorkStore(directory: dir)
        let restoredOutbox = MALProgressOutbox(directory: dir)
        let restoredStore = LocalMatchStore(directory: dir)
        let restored = LocalMatchingCoordinator(works: restoredWorks, matches: restoredStore,
            progress: progressCoordinator(outbox: restoredOutbox, works: restoredWorks), metadataChanged: { _ in })
        XCTAssertEqual(restoredStore.record(for: incumbent)?.originalLocalWorkID, local)
        XCTAssertNil(restored.unmatch(workID: local))
        XCTAssertEqual(restoredOutbox.summary(userID: 7).pending, 1)
        XCTAssertEqual(restoredOutbox.summary(userID: 7).deferred, 0)
        XCTAssertEqual(restoredOutbox.nextEligible(userID: 7, at: .distantFuture)?.mangaID, 608)
        XCTAssertEqual(restoredOutbox.nextEligible(userID: 7, at: .distantFuture)?.workID, incumbent)
        XCTAssertEqual(restoredWorks.work(local)?.externalIds.mal, 607)
    }

    @MainActor func testRefusedChangeMatchPreflightPreservesAllPersistedState() throws {
        let dir = makeTestDirectory("LocalMatchRefusedChangeBytes")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let remote = manga("old-remote", source: "remote")
        let unrelated = manga("unrelated", source: "other")
        _ = works.mint(from: unrelated)
        let store = LocalMatchStore(directory: dir)
        let outbox = MALProgressOutbox(directory: dir)
        var notifications = 0
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: outbox, works: works),
            metadataChanged: { _ in notifications += 1 })
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 609, anilist: 709),
                                           remoteListing: remote), .confirmed(local))
        try outbox.enqueue(userID: 7, mangaID: 609, desiredProgress: 3, completedAt: Date(), workID: local)
        try outbox.defer(userID: 7, workID: local, desiredProgress: 4, completedAt: Date())
        works.flush()
        let before = try persistedMatchingState(at: dir)

        guard case .failed = coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 610, anilist: nil),
            remoteListing: unrelated, combine: true) else { return XCTFail("expected unrelated Listing refusal") }

        works.flush()
        XCTAssertEqual(try persistedMatchingState(at: dir), before)
        XCTAssertEqual(notifications, 1)
        XCTAssertEqual(works.canonicalWorkID(local), local)
        XCTAssertEqual(coordinator.listingOwnership(localWorkID: local, ids: ExternalIDs(mal: 610, anilist: nil),
                                                    candidate: unrelated), .ownedByOtherWork(title: "unrelated"))
    }

    @MainActor func testReconfirmAndUnmatchKeepPredatingLocalIdentityAndListing() {
        let dir = makeTestDirectory("LocalMatchPredatingIdentity")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID, mal: 611))
        _ = works.setExternalIds(ExternalIDs(mal: nil, anilist: 711), on: local)
        let remote = manga("remote", source: "remote")
        XCTAssertEqual(works.linkListing(remote, to: local), .added)
        let store = LocalMatchStore(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir), works: works), metadataChanged: { _ in })
        let ids = ExternalIDs(mal: 611, anilist: 711)
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ids, remoteListing: remote), .confirmed(local))
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ids, remoteListing: remote), .confirmed(local))
        XCTAssertNil(store.record(for: local)?.remoteListing)
        XCTAssertNil(store.record(for: local)?.introducedMalID)
        XCTAssertNil(store.record(for: local)?.introducedAniListID)
        XCTAssertNil(coordinator.unmatch(workID: local))
        XCTAssertEqual(works.work(local)?.externalIds, ids)
        XCTAssertEqual(works.workId(for: ListingKey(remote)), local)
    }

    @MainActor func testChangeMatchWithSplitExternalOwnersRefusesWithoutUndo() throws {
        let dir = makeTestDirectory("LocalMatchSplitExternalOwners")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        _ = works.mint(from: manga("mal-owner", mal: 613))
        let other = works.mint(from: manga("anilist-owner", source: "other"))
        _ = works.setExternalIds(ExternalIDs(mal: nil, anilist: 713), on: other)
        let store = LocalMatchStore(directory: dir)
        let outbox = MALProgressOutbox(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: outbox, works: works), metadataChanged: { _ in })
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 612, anilist: 712)), .confirmed(local))
        try outbox.enqueue(userID: 7, mangaID: 612, desiredProgress: 2, completedAt: Date(), workID: local)
        works.flush()
        let before = try persistedMatchingState(at: dir)

        guard case .failed = coordinator.confirm(localWorkID: local,
            ids: ExternalIDs(mal: 613, anilist: 713), combine: true) else { return XCTFail("expected split-owner refusal") }

        works.flush()
        XCTAssertEqual(try persistedMatchingState(at: dir), before)
        XCTAssertEqual(works.canonicalWorkID(local), local)
    }

    @MainActor func testListingOwnershipDisablesIncumbentWhenMergeIsRefused() {
        let dir = makeTestDirectory("LocalMatchOwnershipMergeRefusal")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let remote = manga("remote", source: "remote")
        XCTAssertEqual(works.linkListing(remote, to: local), .added)
        XCTAssertEqual(works.removeListing(ListingKey(remote), from: local, keepingReadState: true), .removed)
        let incumbent = works.mint(from: manga("incumbent", mal: 614))
        XCTAssertEqual(works.linkListing(remote, to: incumbent), .added)
        let coordinator = LocalMatchingCoordinator(works: works, matches: LocalMatchStore(directory: dir),
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir), works: works), metadataChanged: { _ in })

        XCTAssertEqual(coordinator.listingOwnership(localWorkID: local, ids: ExternalIDs(mal: 614, anilist: nil),
                                                    candidate: remote), .ownedByOtherWork(title: "incumbent"))
        XCTAssertFalse(works.canConfirmExternalIds(ExternalIDs(mal: 614, anilist: nil), on: local, linking: remote))
    }

    @MainActor func testChangingMatchIntoIncumbentUnmatchesLatestRecordThroughOriginalAlias() {
        let dir = makeTestDirectory("LocalMatchSupersededAliasRecord")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let incumbent = works.mint(from: manga("incumbent", mal: 616))
        let oldRemote = manga("old-remote", source: "remote")
        let newRemote = manga("new-remote", source: "remote")
        let store = LocalMatchStore(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir), works: works), metadataChanged: { _ in })
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 615, anilist: nil),
                                           remoteListing: oldRemote), .confirmed(local))
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 616, anilist: nil),
                                           remoteListing: newRemote, combine: true), .confirmed(incumbent))
        works.flush()

        let restoredWorks = WorkStore(directory: dir)
        let restoredStore = LocalMatchStore(directory: dir)
        let restored = LocalMatchingCoordinator(works: restoredWorks, matches: restoredStore,
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir), works: restoredWorks),
            metadataChanged: { _ in })
        XCTAssertNil(restored.unmatch(workID: local))
        XCTAssertNil(restoredWorks.workId(for: ListingKey(newRemote)))
        XCTAssertNil(restoredWorks.workId(for: ListingKey(oldRemote)))
        XCTAssertEqual(restoredWorks.work(local)?.externalIds.mal, 616)
        XCTAssertEqual(restoredStore.record(for: incumbent)?.status, .unmatched)
        XCTAssertNil(restoredStore.record(for: local))
    }

    @MainActor func testRefusedSourceAndCombineKeepOldListingAndPersistedProgress() throws {
        let dir = makeTestDirectory("LocalMatchRefusedSourceCombineBytes")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let incumbent = works.mint(from: manga("incumbent", mal: 618))
        let remote = manga("old-remote", source: "remote")
        let store = LocalMatchStore(directory: dir)
        let outbox = MALProgressOutbox(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: outbox, works: works), sourceAvailable: { $0 != "disabled" },
            metadataChanged: { _ in })
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 617, anilist: 717),
                                           remoteListing: remote), .confirmed(local))
        try outbox.enqueue(userID: 7, mangaID: 617, desiredProgress: 3, completedAt: Date(), workID: local)
        try outbox.defer(userID: 7, workID: local, desiredProgress: 4, completedAt: Date())
        works.flush()
        let before = try persistedMatchingState(at: dir)

        guard case .combineRequired(let owner, _) = coordinator.confirm(localWorkID: local,
            ids: ExternalIDs(mal: 618, anilist: nil)) else { return XCTFail("expected Combine refusal") }
        XCTAssertEqual(owner, incumbent)
        works.flush()
        XCTAssertEqual(try persistedMatchingState(at: dir), before)
        guard case .failed = coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 619, anilist: nil),
            remoteListing: manga("disabled-remote", source: "disabled"), combine: true) else {
            return XCTFail("expected unavailable Source refusal")
        }
        works.flush()
        XCTAssertEqual(try persistedMatchingState(at: dir), before)
        XCTAssertEqual(works.workId(for: ListingKey(remote)), local)
    }

    @MainActor func testUnmatchPreservesUnrelatedIndexesAndIDsDifferentFromRecordedRemoval() {
        let dir = makeTestDirectory("LocalMatchIndexRemovalIsolation")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID, mal: 620))
        _ = works.setExternalIds(ExternalIDs(mal: nil, anilist: 720), on: local)
        let unrelated = works.mint(from: manga("unrelated", mal: 621))
        _ = works.setExternalIds(ExternalIDs(mal: nil, anilist: 721), on: unrelated)
        let store = LocalMatchStore(directory: dir)
        store.save(LocalMatchRecord(localWorkID: local, status: .confirmed,
                                   malID: 622, aniListID: 722, introducedMalID: 622, introducedAniListID: 722))
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir), works: works), metadataChanged: { _ in })

        XCTAssertNil(coordinator.unmatch(workID: local))
        XCTAssertEqual(works.work(local)?.externalIds, ExternalIDs(mal: 620, anilist: 720))
        XCTAssertEqual(works.workId(externalId: ExternalIDs(mal: 620, anilist: nil)), local)
        XCTAssertEqual(works.workId(externalId: ExternalIDs(mal: nil, anilist: 720)), local)
        XCTAssertEqual(works.workId(externalId: ExternalIDs(mal: 621, anilist: nil)), unrelated)
        XCTAssertEqual(works.workId(externalId: ExternalIDs(mal: nil, anilist: 721)), unrelated)
    }

    private func persistedMatchingState(at directory: URL) throws -> [Data] {
        try ["works.json", "local-matches.json", "mal-progress-outbox.json"].map {
            try Data(contentsOf: directory.appendingPathComponent($0))
        }
    }

    @MainActor func testChangeMatchToSameIdKeepsIntroducedIdsForUnmatch() {
        let dir = makeTestDirectory("LocalMatchChangeSameID")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let store = LocalMatchStore(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir), works: works), metadataChanged: { _ in })
        let ids = ExternalIDs(mal: 501, anilist: nil)
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ids), .confirmed(local))
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ids), .confirmed(local))
        XCTAssertEqual(store.record(for: local)?.introducedMalID, 501)
        XCTAssertNil(coordinator.unmatch(workID: local))
        XCTAssertNil(works.work(local)?.externalIds.mal)
    }

    @MainActor func testChangeMatchToDifferentIdReplacesTheId() {
        let dir = makeTestDirectory("LocalMatchChangeDifferentID")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let store = LocalMatchStore(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir), works: works), metadataChanged: { _ in })
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 502, anilist: nil)), .confirmed(local))
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 503, anilist: nil)), .confirmed(local))
        XCTAssertEqual(works.work(local)?.externalIds.mal, 503)
        XCTAssertEqual(store.record(for: local)?.introducedMalID, 503)
        XCTAssertNil(coordinator.unmatch(workID: local))
        XCTAssertNil(works.work(local)?.externalIds.mal)
    }

    @MainActor func testChangeMatchRemovesPreviousRemoteListing() {
        let dir = makeTestDirectory("LocalMatchChangeListing")
        let works = WorkStore(directory: dir)
        let localListing = manga("local", source: LocalSource.sourceID)
        let local = works.mint(from: localListing)
        let first = manga("first", source: "remote")
        let second = manga("second", source: "remote")
        let coordinator = LocalMatchingCoordinator(works: works, matches: LocalMatchStore(directory: dir),
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir), works: works), metadataChanged: { _ in })
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 504, anilist: nil),
                                           remoteListing: first), .confirmed(local))
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 505, anilist: nil),
                                           remoteListing: second), .confirmed(local))
        XCTAssertFalse(works.work(local)?.listings.contains(ListingKey(first)) ?? true)
        XCTAssertTrue(works.work(local)?.removedListings.contains(where: { $0.key == ListingKey(first) && $0.keepsReadState }) ?? false)
        XCTAssertTrue(works.work(local)?.listings.contains(ListingKey(localListing)) ?? false)
    }

    @MainActor func testListingOwnershipDistinguishesLocalAndOtherOwners() {
        let dir = makeTestDirectory("LocalMatchListingOwnership")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let incumbent = works.mint(from: manga("incumbent", source: "remote", mal: 506))
        let other = works.mint(from: manga("other", source: "other"))
        let coordinator = LocalMatchingCoordinator(works: works, matches: LocalMatchStore(directory: dir),
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir), works: works), metadataChanged: { _ in })
        let ids = ExternalIDs(mal: 506, anilist: nil)
        XCTAssertEqual(coordinator.listingOwnership(localWorkID: local, ids: ids,
                                                    candidate: manga("fresh", source: "fresh")), .linkable)
        XCTAssertEqual(coordinator.listingOwnership(localWorkID: local, ids: ids,
            candidate: manga("local", source: LocalSource.sourceID)), .alreadyLinked)
        XCTAssertEqual(coordinator.listingOwnership(localWorkID: local, ids: ids,
            candidate: manga("incumbent", source: "remote", mal: 506)), .alreadyLinked)
        XCTAssertEqual(coordinator.listingOwnership(localWorkID: local, ids: ids,
            candidate: manga("other", source: "other")),
            .ownedByOtherWork(title: works.work(other)?.displayTitle ?? ""))
        XCTAssertNotNil(works.work(incumbent))
    }

    @MainActor func testConfirmAcceptsLinkableListing() {
        let dir = makeTestDirectory("LocalMatchLinkableListing")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let remote = manga("remote", source: "remote")
        let coordinator = LocalMatchingCoordinator(works: works, matches: LocalMatchStore(directory: dir),
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir), works: works), metadataChanged: { _ in })
        let ids = ExternalIDs(mal: 507, anilist: nil)
        XCTAssertEqual(coordinator.listingOwnership(localWorkID: local, ids: ids, candidate: remote), .linkable)
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ids, remoteListing: remote), .confirmed(local))
    }

    @MainActor func testRefusedChangeMatchChangesNothing() throws {
        let dir = makeTestDirectory("LocalMatchRefusedChange")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let incumbent = works.mint(from: manga("incumbent", source: "incumbent", mal: 509))
        let outbox = MALProgressOutbox(directory: dir)
        try outbox.defer(userID: 7, workID: local, desiredProgress: 4, completedAt: Date())
        let store = LocalMatchStore(directory: dir)
        let initial = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: outbox, works: works), metadataChanged: { _ in })
        XCTAssertEqual(initial.confirm(localWorkID: local, ids: ExternalIDs(mal: 508, anilist: nil)), .confirmed(local))

        let oldRecord = store.record(for: local)
        let oldLocal = works.work(local)
        let oldIncumbent = works.work(incumbent)
        let oldOutboxSummary = outbox.summary(userID: 7)
        let combineCoordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: outbox, works: works), metadataChanged: { _ in })
        guard case .combineRequired = combineCoordinator.confirm(localWorkID: local,
            ids: ExternalIDs(mal: 509, anilist: nil)) else { return XCTFail("expected combine refusal") }
        XCTAssertEqual(store.record(for: local), oldRecord)
        XCTAssertEqual(works.work(local)?.externalIds, oldLocal?.externalIds)
        XCTAssertEqual(works.work(local)?.listings, oldLocal?.listings)
        XCTAssertEqual(works.work(local)?.removedListings, oldLocal?.removedListings)
        XCTAssertEqual(works.work(incumbent)?.externalIds, oldIncumbent?.externalIds)
        XCTAssertEqual(works.work(incumbent)?.listings, oldIncumbent?.listings)
        XCTAssertEqual(works.work(incumbent)?.removedListings, oldIncumbent?.removedListings)
        XCTAssertEqual(outbox.summary(userID: 7), oldOutboxSummary)

        let unavailable = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: outbox, works: works), sourceAvailable: { _ in false },
            metadataChanged: { _ in })
        guard case .failed = unavailable.confirm(localWorkID: local,
            ids: ExternalIDs(mal: 510, anilist: nil), remoteListing: manga("remote", source: "disabled")) else {
            return XCTFail("expected unavailable-source refusal")
        }
        XCTAssertEqual(store.record(for: local), oldRecord)
        XCTAssertEqual(works.work(local)?.externalIds, oldLocal?.externalIds)
        XCTAssertEqual(works.work(local)?.listings, oldLocal?.listings)
        XCTAssertEqual(works.work(local)?.removedListings, oldLocal?.removedListings)
        XCTAssertEqual(works.work(incumbent)?.externalIds, oldIncumbent?.externalIds)
        XCTAssertEqual(works.work(incumbent)?.listings, oldIncumbent?.listings)
        XCTAssertEqual(works.work(incumbent)?.removedListings, oldIncumbent?.removedListings)
        XCTAssertEqual(outbox.summary(userID: 7), oldOutboxSummary)
    }

    @MainActor func testChangeMatchDropsOldUndeliveredProgress() throws {
        let dir = makeTestDirectory("LocalMatchChangeProgress")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let outbox = MALProgressOutbox(directory: dir)
        let store = LocalMatchStore(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: outbox, works: works), metadataChanged: { _ in })
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 511, anilist: nil)), .confirmed(local))
        try outbox.enqueue(userID: 7, mangaID: 511, desiredProgress: 4, completedAt: Date(), workID: local)
        let delivered = try XCTUnwrap(outbox.nextEligible(userID: 7, at: .distantFuture))
        try outbox.markDelivered(delivered)
        try outbox.defer(userID: 7, workID: local, desiredProgress: 5, completedAt: Date())
        try outbox.enqueue(userID: 7, mangaID: 512, desiredProgress: 1, completedAt: Date(), workID: local)
        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 512, anilist: nil)), .confirmed(local))
        XCTAssertEqual(outbox.summary(userID: 7).pending, 0)
        XCTAssertEqual(outbox.summary(userID: 7).deferred, 0)
        XCTAssertNil(outbox.nextEligible(userID: 7, at: .distantFuture))
    }

    func testLocalEvidenceUsesTitlesNotChapterNumbers() {
        let item = LocalItemRecord(itemId: "x", title: "ignored", sourceFilename: "Series_12.cbz",
                                   sha256: "", byteSize: 1, importedAt: Date(), chapters: [],
                                   comicInfo: ComicInfo(series: " Series ", title: "Chapter 12", number: "12",
                                                        volume: "3", summary: nil, writer: nil, genres: [],
                                                        frontCoverPageIndex: nil))
        XCTAssertEqual(LocalTitleEvidence(items: [item]).titles, ["Series", "Chapter 12", "Series 12"])
    }

    func testEvidenceDeduplicatesAndKeepsOrder() {
        let item = LocalItemRecord(itemId: "x", title: "", sourceFilename: "Series.cbz", sha256: "",
                                   byteSize: 1, importedAt: Date(), chapters: [],
                                   comicInfo: ComicInfo(series: "Series", title: "Series", number: "1", volume: "1",
                                                        summary: nil, writer: nil, genres: [], frontCoverPageIndex: nil))
        XCTAssertEqual(LocalTitleEvidence(items: [item]).titles, ["Series"])
    }

    @MainActor func testCancelledCombineDoesNotWrite() {
        let dir = makeTestDirectory("LocalMatchCancel")
        let works = WorkStore(directory: dir)
        let incumbent = works.mint(from: manga("inc", mal: 41))
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let store = LocalMatchStore(directory: dir)
        let progress = progressCoordinator(outbox: MALProgressOutbox(directory: dir))
        let coordinator = LocalMatchingCoordinator(works: works, matches: store, progress: progress,
                                                   metadataChanged: { _ in XCTFail("must not notify") })
        guard case .combineRequired(let owner, let warning) = coordinator.confirm(
            localWorkID: local, ids: ExternalIDs(mal: 41, anilist: nil)) else {
            return XCTFail("expected combine decision")
        }
        XCTAssertEqual(owner, incumbent)
        XCTAssertTrue(warning.contains("can't be undone"))
        XCTAssertNil(store.record(for: local))
        XCTAssertNil(works.work(local)?.externalIds.mal)
        XCTAssertEqual(works.work(incumbent)?.listings, [ListingKey(manga("inc", mal: 41))])
    }

    @MainActor func testUnmatchPreservesLocalData() {
        let dir = makeTestDirectory("LocalMatchUnmatch")
        let works = WorkStore(directory: dir)
        let local = manga("local", source: LocalSource.sourceID)
        let id = works.mint(from: local)
        let store = LocalMatchStore(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
                                                   progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir)),
                                                   metadataChanged: { _ in })
        _ = coordinator.confirm(localWorkID: id, ids: ExternalIDs(mal: 51, anilist: nil))
        XCTAssertNil(coordinator.unmatch(workID: id))
        XCTAssertEqual(works.work(id)?.listings, [ListingKey(local)])
        XCTAssertNil(works.work(id)?.externalIds.mal)
        XCTAssertEqual(store.record(for: id)?.status, .unmatched)
    }

    @MainActor func testConfirmPostsMetadataChangeForCanonicalSurvivor() {
        let dir = makeTestDirectory("LocalMatchMetadataChanged")
        let works = WorkStore(directory: dir)
        let incumbent = works.mint(from: manga("incumbent", mal: 52))
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let coordinator = LocalMatchingCoordinator(works: works, matches: LocalMatchStore(directory: dir),
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir)),
            metadataChanged: { XCTAssertEqual($0, incumbent) },
            requestMetadata: { XCTAssertEqual($0, incumbent) })
        XCTAssertEqual(coordinator.confirm(localWorkID: local,
            ids: ExternalIDs(mal: 52, anilist: nil), combine: true), .confirmed(incumbent))
        XCTAssertEqual(LocalMatchStore(directory: dir).record(for: incumbent)?.status, .confirmed)
    }

    @MainActor func testConfirmPromotesDeferredProgressThroughMergedAlias() throws {
        let dir = makeTestDirectory("LocalMatchProgressPromotion")
        let works = WorkStore(directory: dir)
        let incumbent = works.mint(from: manga("incumbent", mal: 92))
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let outbox = MALProgressOutbox(directory: dir)
        try outbox.defer(userID: 7, workID: local, desiredProgress: 7, completedAt: Date())
        let progress = MALProgressCoordinator(outbox: outbox, client: LocalMatchDelivery(),
            account: LocalMatchAccount(), malID: { works.work($0)?.externalIds.mal },
            canonicalWorkID: { works.canonicalWorkID($0) })
        let coordinator = LocalMatchingCoordinator(works: works, matches: LocalMatchStore(directory: dir),
            progress: progress, metadataChanged: { _ in })
        XCTAssertEqual(coordinator.confirm(localWorkID: local,
            ids: ExternalIDs(mal: 92, anilist: nil), combine: true), .confirmed(incumbent))
        XCTAssertEqual(outbox.summary(userID: 7).deferred, 0)
        XCTAssertEqual(outbox.nextEligible(userID: 7, at: .distantFuture)?.mangaID, 92)
        XCTAssertEqual(outbox.nextEligible(userID: 7, at: .distantFuture)?.desiredProgress, 7)
    }

    @MainActor func testUnmatchAfterMergeRemovesPromotedAliasProgressOnly() throws {
        let dir = makeTestDirectory("LocalMatchUnmatchMergedProgress")
        let works = WorkStore(directory: dir)
        let incumbent = works.mint(from: manga("incumbent", mal: 93))
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let other = works.mint(from: manga("other", source: LocalSource.sourceID))
        let outbox = MALProgressOutbox(directory: dir)
        try outbox.defer(userID: 7, workID: local, desiredProgress: 8, completedAt: Date())
        try outbox.enqueue(userID: 7, mangaID: 94, desiredProgress: 3, completedAt: Date(), workID: other)
        let progress = progressCoordinator(outbox: outbox, works: works)
        let store = LocalMatchStore(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store, progress: progress,
                                                   metadataChanged: { _ in })

        XCTAssertEqual(coordinator.confirm(localWorkID: local,
            ids: ExternalIDs(mal: 93, anilist: nil), combine: true), .confirmed(incumbent))
        XCTAssertEqual(outbox.nextEligible(userID: 7, at: .distantFuture)?.mangaID, 93)
        try outbox.defer(userID: 7, workID: local, desiredProgress: 9, completedAt: Date())
        XCTAssertEqual(outbox.summary(userID: 7).deferred, 1)

        XCTAssertNil(coordinator.unmatch(workID: local))

        XCTAssertEqual(outbox.nextEligible(userID: 7, at: .distantFuture)?.mangaID, 94)
        XCTAssertEqual(outbox.summary(userID: 7).pending, 1)
        XCTAssertEqual(outbox.summary(userID: 7).deferred, 0)
    }

    @MainActor func testFailedListingLinkDoesNotPersistPartialMerge() {
        let dir = makeTestDirectory("LocalMatchFailedListingPreflight")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let remote = manga("remote", source: "remote")
        XCTAssertEqual(works.linkListing(remote, to: local), .added)
        XCTAssertEqual(works.removeListing(ListingKey(remote), from: local, keepingReadState: true), .removed)
        let incumbent = works.mint(from: manga("incumbent", source: "incumbent", mal: 95))
        XCTAssertEqual(works.linkListing(remote, to: incumbent), .added)
        let store = LocalMatchStore(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir)), metadataChanged: { _ in })
        let localBefore = works.work(local)
        let incumbentBefore = works.work(incumbent)

        guard case .failed = coordinator.confirm(localWorkID: local,
            ids: ExternalIDs(mal: 95, anilist: nil), remoteListing: remote, combine: true) else {
            return XCTFail("expected listing refusal")
        }

        XCTAssertEqual(works.canonicalWorkID(local), local)
        XCTAssertEqual(works.work(local)?.listings, localBefore?.listings)
        XCTAssertEqual(works.work(local)?.removedListings, localBefore?.removedListings)
        XCTAssertEqual(works.work(local)?.externalIds, localBefore?.externalIds)
        XCTAssertEqual(works.work(incumbent)?.listings, incumbentBefore?.listings)
        XCTAssertEqual(works.work(incumbent)?.removedListings, incumbentBefore?.removedListings)
        XCTAssertEqual(works.work(incumbent)?.externalIds, incumbentBefore?.externalIds)
        XCTAssertNil(store.record(for: local))
    }

    @MainActor func testUnmatchKeepsIncumbentListingAlreadyPresentBeforeConfirmation() {
        let dir = makeTestDirectory("LocalMatchUnmatchExistingListing")
        let works = WorkStore(directory: dir)
        let remote = manga("remote", source: "remote")
        let incumbent = works.mint(from: manga("incumbent", source: "incumbent", mal: 96))
        XCTAssertEqual(works.linkListing(remote, to: incumbent), .added)
        let localListing = manga("local", source: LocalSource.sourceID)
        let local = works.mint(from: localListing)
        let store = LocalMatchStore(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir)), metadataChanged: { _ in })

        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 96, anilist: nil),
            remoteListing: remote, combine: true), .confirmed(incumbent))
        XCTAssertNil(coordinator.unmatch(workID: local))

        XCTAssertTrue(works.work(incumbent)?.listings.contains(ListingKey(remote)) == true)
        XCTAssertTrue(works.work(incumbent)?.listings.contains(ListingKey(localListing)) == true)
    }

    @MainActor func testUnmatchPreservesIncumbentExternalIDAndProgress() throws {
        let dir = makeTestDirectory("LocalMatchKeepIncumbentIdentity")
        let works = WorkStore(directory: dir)
        let incumbent = works.mint(from: manga("incumbent", mal: 5))
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let outbox = MALProgressOutbox(directory: dir)
        try outbox.enqueue(userID: 7, mangaID: 5, desiredProgress: 3,
                           completedAt: Date(), workID: incumbent)
        let coordinator = LocalMatchingCoordinator(works: works, matches: LocalMatchStore(directory: dir),
            progress: progressCoordinator(outbox: outbox, works: works), metadataChanged: { _ in })

        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 5, anilist: nil),
                                            combine: true), .confirmed(incumbent))
        XCTAssertNil(coordinator.unmatch(workID: local))

        XCTAssertEqual(works.work(incumbent)?.externalIds.mal, 5)
        XCTAssertEqual(outbox.nextEligible(userID: 7, at: .distantFuture)?.workID, incumbent)
        XCTAssertEqual(outbox.summary(userID: 7).pending, 1)
    }

    @MainActor func testUnmatchRemovesExternalIDIntroducedByNonCombineMatch() {
        let dir = makeTestDirectory("LocalMatchRemoveIntroducedID")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        let coordinator = LocalMatchingCoordinator(works: works, matches: LocalMatchStore(directory: dir),
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir), works: works),
            metadataChanged: { _ in })

        XCTAssertEqual(coordinator.confirm(localWorkID: local,
            ids: ExternalIDs(mal: 7, anilist: nil)), .confirmed(local))
        XCTAssertEqual(works.work(local)?.externalIds.mal, 7)
        XCTAssertNil(coordinator.unmatch(workID: local))
        XCTAssertNil(works.work(local)?.externalIds.mal)
    }

    @MainActor func testUnmatchPreservesLocalExternalIDMergedIntoIncumbent() {
        let dir = makeTestDirectory("LocalMatchKeepLocalExternalID")
        let works = WorkStore(directory: dir)
        let incumbent = works.mint(from: manga("incumbent", mal: 5))
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        _ = works.setExternalIds(ExternalIDs(mal: nil, anilist: 9), on: local)
        let coordinator = LocalMatchingCoordinator(works: works, matches: LocalMatchStore(directory: dir),
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir), works: works),
            metadataChanged: { _ in })

        XCTAssertEqual(coordinator.confirm(localWorkID: local, ids: ExternalIDs(mal: 5, anilist: 9),
                                            combine: true), .confirmed(incumbent))
        XCTAssertNil(coordinator.unmatch(workID: local))

        XCTAssertEqual(works.work(incumbent)?.externalIds.mal, 5)
        XCTAssertEqual(works.work(incumbent)?.externalIds.anilist, 9)
    }

    @MainActor func testUnmatchClearsOnlyTheRecordedExternalIDValue() {
        let dir = makeTestDirectory("LocalMatchUnmatchDifferentExternalID")
        let works = WorkStore(directory: dir)
        let local = works.mint(from: manga("local", source: LocalSource.sourceID))
        _ = works.confirmExternalIds(ExternalIDs(mal: 97, anilist: nil), on: local)
        let store = LocalMatchStore(directory: dir)
        store.save(LocalMatchRecord(localWorkID: local, status: .confirmed, malID: 98,
                                    introducedMalID: 98))
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir)), metadataChanged: { _ in })

        XCTAssertNil(coordinator.unmatch(workID: local))

        XCTAssertEqual(works.work(local)?.externalIds.mal, 97)
    }

    @MainActor func testUnmatchAfterMergeDoesNotSplitWorks() {
        let dir = makeTestDirectory("LocalMatchMergedUnmatch")
        let works = WorkStore(directory: dir)
        let incumbentListing = manga("inc", mal: 61)
        let localListing = manga("local", source: LocalSource.sourceID)
        let incumbent = works.mint(from: incumbentListing)
        let local = works.mint(from: localListing)
        let store = LocalMatchStore(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
                                                   progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir)),
                                                   metadataChanged: { _ in })
        guard case .confirmed(let survivor) = coordinator.confirm(localWorkID: local,
            ids: ExternalIDs(mal: 61, anilist: nil), combine: true) else { return XCTFail("confirmation failed") }
        XCTAssertEqual(survivor, incumbent)
        XCTAssertNil(coordinator.unmatch(workID: local))
        XCTAssertEqual(works.work(local)?.id, incumbent)
        XCTAssertEqual(Set(works.work(incumbent)?.listings ?? []), Set([ListingKey(incumbentListing), ListingKey(localListing)]))
        XCTAssertEqual(works.work(incumbent)?.externalIds.mal, 61)
    }

    @MainActor func testFailedMatchDoesNotPersistPartialIdentity() {
        let dir = makeTestDirectory("LocalMatchFailure")
        let works = WorkStore(directory: dir)
        let local = manga("local", source: LocalSource.sourceID)
        let id = works.mint(from: local)
        let store = LocalMatchStore(directory: dir)
        let coordinator = LocalMatchingCoordinator(works: works, matches: store,
            progress: progressCoordinator(outbox: MALProgressOutbox(directory: dir)),
            sourceAvailable: { _ in false }, metadataChanged: { _ in XCTFail("must not notify") })
        let remote = manga("remote", source: "disabled")
        guard case .failed = coordinator.confirm(localWorkID: id,
            ids: ExternalIDs(mal: 70, anilist: nil), remoteListing: remote) else { return XCTFail("expected retryable error") }
        XCTAssertNil(store.record(for: id))
        XCTAssertNil(works.work(id)?.externalIds.mal)
        XCTAssertFalse(works.work(id)?.listings.contains(ListingKey(remote)) ?? true)
    }

    @MainActor private func progressCoordinator(outbox: MALProgressOutbox,
                                                works: WorkStore? = nil) -> MALProgressCoordinator {
        MALProgressCoordinator(outbox: outbox, client: LocalMatchDelivery(), account: LocalMatchAccount(),
                               malID: { works?.work($0)?.externalIds.mal },
                               canonicalWorkID: { works?.canonicalWorkID($0) ?? $0 })
    }

    private func manga(_ id: String, source: String = "mangadex", mal: Int? = nil) -> Manga {
        Manga(id: id, sourceId: source, title: id, description: "", status: "ongoing",
              year: nil, coverURL: nil, malId: mal)
    }
}

private struct ReadOnTestSource: MangaSource {
    let id: String
    let name = "Read-on test source"
    func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func mangaDetail(id: String) async throws -> MangaDetail {
        MangaDetail(description: "Detail \(self.id)/\(id)", authors: [], tags: [], contentRating: nil)
    }
    func chapters(mangaId: String) async throws -> [Chapter] {
        [Chapter(id: "\(id)/\(mangaId)/chapter", number: "1", title: "Requested exact copy")]
    }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
}
