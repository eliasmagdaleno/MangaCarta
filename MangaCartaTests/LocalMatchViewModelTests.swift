import XCTest
@testable import MangaCarta

@MainActor
final class LocalMatchViewModelTests: XCTestCase {
    private let id = WorkID()
    private let fixtureWork = Work(id: WorkID(), displayTitle: "Library title", knownTitles: ["Library title"],
                                   externalIds: ExternalIDs(mal: nil, anilist: nil),
                                   listings: [ListingKey(sourceId: LocalSource.sourceID, mangaId: "local")])

    private func candidate(_ id: Int = 73, ambiguous: Bool = false) -> MALEntityResolver.ScoredCandidate {
        .init(malID: id, matchedTitle: "Series", score: 0.97,
              titles: ["Provider title", "Series"], isAmbiguous: ambiguous)
    }

    func testLocalEvidenceReachesResolverAndDecidingSpellingAndScoreAreRecorded() async {
        let evidence = LocalTitleEvidence(items: [item("Series", title: "Comic Title")])
        var recorded: [LocalMatchEvidence] = []
        var providerTitle: String?
        let model = LocalMatchViewModel(workID: id, work: fixtureWork, evidence: evidence,
            searchCandidates: { work in
                XCTAssertTrue(work.knownTitles.contains("Series"))
                XCTAssertTrue(work.knownTitles.contains("Comic Title"))
                XCTAssertEqual(work.displayTitle, "Library title")
                return [self.candidate()]
            },
            confirm: { _, _, title, values, _, _ in
                providerTitle = title
                recorded = values
                return .confirmed(self.id)
            })

        await model.load()
        model.select(73)
        await model.confirmSelection()
        model.skipSource()

        XCTAssertEqual(providerTitle, "Provider title")
        XCTAssertEqual(recorded.first?.titleSpelling, "Series")
        XCTAssertEqual(recorded.first?.score, 0.97)
    }

    func testAmbiguousCandidateIsNeverPreselectedAndSelectionClearsOnSearch() async {
        var searches = 0
        let model = LocalMatchViewModel(workID: id, work: fixtureWork,
            evidence: LocalTitleEvidence(items: [item("Series", title: nil)]),
            searchCandidates: { _ in
                searches += 1
                return [self.candidate(ambiguous: true)]
            }, confirm: { _, _, _, _, _, _ in .confirmed(self.id) })

        await model.load()
        XCTAssertNil(model.selectedID)
        model.select(73)
        model.searchText = "Another title"
        await model.searchAgain()
        XCTAssertNil(model.selectedID)
        XCTAssertEqual(searches, 2)
    }

    func testSearchAgainUsesOnlyEditedSpellingsOnWorkCopy() async {
        var queries: [[String]] = []
        let model = LocalMatchViewModel(workID: id, work: fixtureWork,
            evidence: LocalTitleEvidence(items: [item("Series", title: "Comic Title")]),
            searchCandidates: { work in
                queries.append(work.knownTitles)
                return [self.candidate()]
            }, confirm: { _, _, _, _, _, _ in .confirmed(self.id) })

        await model.load()
        model.searchText = "Comic Title"
        await model.searchAgain()

        XCTAssertEqual(queries[0], ["Library title", "Series", "Comic Title", "filename"])
        XCTAssertEqual(queries[1], ["Comic Title"])
        XCTAssertEqual(fixtureWork.knownTitles, ["Library title"])
    }

    func testSuccessfulConfirmationShowsDoneAndCannotConfirmTwice() async {
        var confirmations = 0
        let model = LocalMatchViewModel(workID: id, work: fixtureWork,
            evidence: LocalTitleEvidence(items: []), searchCandidates: { _ in [self.candidate()] },
            confirm: { _, _, _, _, _, _ in confirmations += 1; return .confirmed(self.id) })
        await model.load()
        model.select(73)
        await model.confirmSelection()
        model.skipSource()
        model.skipSource()

        XCTAssertEqual(model.state, .done("Match confirmed."))
        XCTAssertEqual(confirmations, 1)
    }

    func testNoResultAndSearchErrorDoNotConfirm() async {
        var confirmations = 0
        let empty = LocalMatchViewModel(workID: id, work: fixtureWork,
            evidence: LocalTitleEvidence(items: []), searchCandidates: { _ in [] },
            confirm: { _, _, _, _, _, _ in confirmations += 1; return .confirmed(self.id) })
        await empty.load()
        XCTAssertEqual(empty.state, .noConfidentMatch)
        await empty.confirmSelection()
        XCTAssertEqual(confirmations, 0)

        let failed = LocalMatchViewModel(workID: id, work: fixtureWork,
            evidence: LocalTitleEvidence(items: []), searchCandidates: { _ in throw TestFailure.network },
            confirm: { _, _, _, _, _, _ in confirmations += 1; return .confirmed(self.id) })
        await failed.load()
        XCTAssertEqual(failed.state, .failed("Couldn't search right now"))
        XCTAssertEqual(confirmations, 0)
    }

    func testCombineWarningCancelDoesNotWriteAndCombinePassesTrue() async {
        var combineFlags: [Bool] = []
        let model = LocalMatchViewModel(workID: id, work: fixtureWork,
            evidence: LocalTitleEvidence(items: []), searchCandidates: { _ in [self.candidate()] },
            confirm: { _, _, _, _, combine, _ in
                combineFlags.append(combine)
                return combine
                    ? .confirmed(self.id)
                    : .combineRequired(incumbent: self.id, warning: "This can't be undone.")
            })
        await model.load()
        model.select(73)
        await model.confirmSelection()
        model.skipSource()
        XCTAssertEqual(model.combineWarning, "This can't be undone.")
        model.cancelCombine()
        XCTAssertNil(model.combineWarning)
        XCTAssertEqual(combineFlags, [false])
        model.combineSelection()
        XCTAssertEqual(combineFlags, [false, true])
        XCTAssertEqual(model.completionMessage, "Already matched; combined with your existing title.")
        XCTAssertEqual(model.confirmation, .confirmed(id))
    }

    func testMergedMatchUnmatchCopyExplainsCombinedWorksStayTogether() {
        let original = WorkID()
        let survivor = WorkID()
        let record = LocalMatchRecord(localWorkID: survivor, originalLocalWorkID: original,
                                      status: .confirmed, malID: 73)
        XCTAssertTrue(LocalMatchViewModel.unmatchConfirmationMessage(for: record)
            .contains("This does not separate the combined Works."))
        XCTAssertFalse(LocalMatchViewModel.unmatchConfirmationMessage(for: nil)
            .contains("combined Works"))
    }

    func testConfirmationFailureIsRetainedWithoutClaimingSuccess() async {
        let model = LocalMatchViewModel(workID: id, work: fixtureWork,
            evidence: LocalTitleEvidence(items: []), searchCandidates: { _ in [self.candidate()] },
            confirm: { _, _, _, _, _, _ in .failed("Couldn’t save this match. Try again.") })
        await model.load()
        model.select(73)
        await model.confirmSelection()
        model.skipSource()
        XCTAssertEqual(model.confirmation, .failed("Couldn’t save this match. Try again."))
        XCTAssertEqual(model.completionMessage, "Couldn’t save this match. Try again.")
    }

    func testRetainedMALRefusalRemainsVisibleWithCandidatesAndNoCombineWarning() async {
        let refusal = "This title already uses a different MyAnimeList entry. Its current match has been kept."
        let model = LocalMatchViewModel(workID: id, work: fixtureWork,
            evidence: LocalTitleEvidence(items: []), searchCandidates: { _ in [self.candidate()] },
            confirm: { _, _, _, _, _, _ in .failed(refusal) })
        await model.load()
        model.select(73)
        await model.confirmSelection()
        model.skipSource()

        XCTAssertEqual(model.confirmation, .failed(refusal))
        XCTAssertEqual(model.state, .readingSource)
        XCTAssertEqual(model.completionMessage, refusal)
        XCTAssertNil(model.combineWarning)
        XCTAssertEqual(model.selectedID, 73)
        XCTAssertEqual(model.candidates.count, 1)
    }

    func testReadingSourcesFilterMALAndLeaveEveryCopyUnselected() async {
        let same = sourceManga("same", malID: 73)
        let idless = sourceManga("idless", malID: nil)
        let different = sourceManga("different", malID: 74)
        var queries: [[String]] = []
        let model = LocalMatchViewModel(workID: id, work: fixtureWork, evidence: LocalTitleEvidence(items: []),
            searchCandidates: { _ in [self.candidate()] },
            searchSources: { titles in
                queries.append(titles)
                return [self.outcome(.found([same, idless, different]))]
            },
            confirm: { _, _, _, _, _, _ in .confirmed(self.id) })

        await model.load()
        model.select(73)
        await model.confirmSelection()

        XCTAssertEqual(queries, [["Provider title", "Series"]])
        XCTAssertEqual(model.state, .readingSource)
        XCTAssertEqual(model.sourceRows.count, 2)
        guard case .listing(let offeredSame, let sameLabel, let sameEnabled) = model.sourceRows[0],
              case .listing(let offeredIdless, let idlessLabel, let idlessEnabled) = model.sourceRows[1] else {
            return XCTFail("Expected two offered copies")
        }
        XCTAssertEqual(offeredSame, same)
        XCTAssertEqual(sameLabel, "Same MyAnimeList entry")
        XCTAssertTrue(sameEnabled)
        XCTAssertEqual(offeredIdless, idless)
        XCTAssertEqual(idlessLabel, "")
        XCTAssertTrue(idlessEnabled)
        XCTAssertNil(model.selectedListing)
    }

    func testOwnershipRowsStayVisibleDisabledWithSpecificReasons() async {
        let owned = sourceManga("owned", malID: 73)
        let linked = sourceManga("linked", malID: 73)
        let retained = sourceManga("retained", malID: nil)
        var confirmations = 0
        let model = LocalMatchViewModel(workID: id, work: fixtureWork, evidence: LocalTitleEvidence(items: []),
            searchCandidates: { _ in [self.candidate()] },
            searchSources: { _ in [self.outcome(.found([owned, linked, retained]))] },
            listingOwnership: { _, manga in
                switch manga.id {
                case "owned": return .ownedByOtherWork(title: "Other title")
                case "linked": return .alreadyLinked
                default: return .conflictingRetainedMALID
                }
            },
            confirm: { _, _, _, _, _, _ in confirmations += 1; return .confirmed(self.id) })

        await model.load()
        model.select(73)
        await model.confirmSelection()

        XCTAssertEqual(model.sourceRows.count, 3)
        XCTAssertEqual(rowLabel(model.sourceRows[0]), "Already in your library as Other title")
        XCTAssertEqual(rowLabel(model.sourceRows[1]), "Already linked")
        XCTAssertEqual(rowLabel(model.sourceRows[2]),
                       "This title already uses a different MyAnimeList entry. Its current match has been kept.")
        XCTAssertTrue(model.sourceRows.allSatisfy { !$0.isEnabled })
        model.sourceRows.forEach { row in
            if case .listing(let manga, _, _) = row { model.selectListing(manga) }
            XCTAssertNil(model.selectedListing)
        }
        model.useSelectedListing()
        XCTAssertEqual(confirmations, 0)
    }

    func testSourceFailuresAreNamedAndSkipConfirmsIdsOnly() async {
        var confirmedListing: Manga? = sourceManga("unexpected", malID: 73)
        let outcomes = [
            SourceTitleSearch.SourceOutcome(sourceId: "slow", sourceName: "Slow Source", result: .timedOut),
            SourceTitleSearch.SourceOutcome(sourceId: "broken", sourceName: "Broken Source", result: .failed)
        ]
        let model = LocalMatchViewModel(workID: id, work: fixtureWork, evidence: LocalTitleEvidence(items: []),
            searchCandidates: { _ in [self.candidate()] }, searchSources: { _ in outcomes },
            confirm: { _, _, _, _, _, listing in confirmedListing = listing; return .confirmed(self.id) })

        await model.load()
        model.select(73)
        await model.confirmSelection()

        XCTAssertEqual(model.sourceRows.count, 2)
        guard case .timedOut(_, let timedName) = model.sourceRows[0],
              case .failed(_, let failedName) = model.sourceRows[1] else {
            return XCTFail("Expected named failure rows")
        }
        XCTAssertEqual(timedName, "Slow Source")
        XCTAssertEqual(failedName, "Broken Source")
        model.skipSource()
        XCTAssertNil(confirmedListing)
        XCTAssertEqual(model.state, .done("Match confirmed."))
    }

    func testNoSourcesOffersSkip() async {
        var confirmedListing: Manga? = sourceManga("unexpected", malID: 73)
        let model = LocalMatchViewModel(workID: id, work: fixtureWork, evidence: LocalTitleEvidence(items: []),
            searchCandidates: { _ in [self.candidate()] }, searchSources: { _ in [] },
            confirm: { _, _, _, _, _, listing in confirmedListing = listing; return .confirmed(self.id) })

        await model.load()
        model.select(73)
        await model.confirmSelection()
        XCTAssertTrue(model.sourceRows.isEmpty)
        XCTAssertFalse(model.sourceSearchPending)
        model.skipSource()
        XCTAssertNil(confirmedListing)
        XCTAssertEqual(model.state, .done("Match confirmed."))
    }

    func testSkipDuringPendingSearchIgnoresLateCompletion() async {
        let gate = SourceSearchGate()
        let model = LocalMatchViewModel(workID: id, work: fixtureWork, evidence: LocalTitleEvidence(items: []),
            searchCandidates: { _ in [self.candidate()] },
            searchSources: { _ in await gate.search() },
            confirm: { _, _, _, _, _, listing in
                XCTAssertNil(listing)
                return .confirmed(self.id)
            })

        await model.load()
        model.select(73)
        let sourceSearch = Task { await model.confirmSelection() }
        await gate.waitUntilEntered()
        model.skipSource()
        gate.resume([outcome(.found([sourceManga("late", malID: 73)]))])
        await sourceSearch.value

        XCTAssertEqual(model.state, .done("Match confirmed."))
        XCTAssertTrue(model.sourceRows.isEmpty)
    }

    func testCandidateChangeInvalidatesPendingSourceSearch() async {
        let gate = SourceSearchGate()
        let other = candidate(74)
        let model = LocalMatchViewModel(workID: id, work: fixtureWork, evidence: LocalTitleEvidence(items: []),
            searchCandidates: { _ in [self.candidate(), other] },
            searchSources: { _ in await gate.search() },
            confirm: { _, _, _, _, _, _ in .confirmed(self.id) })

        await model.load()
        model.select(73)
        let sourceSearch = Task { await model.confirmSelection() }
        await gate.waitUntilEntered()
        model.select(74)
        gate.resume([outcome(.found([sourceManga("late", malID: 73)]))])
        await sourceSearch.value

        XCTAssertEqual(model.state, .results)
        XCTAssertEqual(model.selectedID, 74)
        XCTAssertTrue(model.sourceRows.isEmpty)
        XCTAssertFalse(model.sourceSearchPending)
    }

    func testDismissalInvalidatesPendingSourceSearch() async {
        let gate = SourceSearchGate()
        let model = LocalMatchViewModel(workID: id, work: fixtureWork, evidence: LocalTitleEvidence(items: []),
            searchCandidates: { _ in [self.candidate()] },
            searchSources: { _ in await gate.search() },
            confirm: { _, _, _, _, _, _ in .confirmed(self.id) })

        await model.load()
        model.select(73)
        let sourceSearch = Task { await model.confirmSelection() }
        await gate.waitUntilEntered()
        model.dismiss()
        gate.resume([outcome(.found([sourceManga("late", malID: 73)]))])
        await sourceSearch.value

        XCTAssertEqual(model.state, .readingSource)
        XCTAssertTrue(model.sourceRows.isEmpty)
        XCTAssertFalse(model.sourceSearchPending)
    }

    func testChosenListingSurvivesCombineWarningAndApproval() async {
        let listing = sourceManga("chosen", malID: 73)
        var received: [Manga?] = []
        let model = LocalMatchViewModel(workID: id, work: fixtureWork, evidence: LocalTitleEvidence(items: []),
            searchCandidates: { _ in [self.candidate()] },
            searchSources: { _ in [self.outcome(.found([listing]))] },
            confirm: { _, _, _, _, combine, remote in
                received.append(remote)
                return combine ? .confirmed(self.id) : .combineRequired(incumbent: self.id,
                                                                         warning: "This can't be undone.")
            })

        await model.load()
        model.select(73)
        await model.confirmSelection()
        model.selectListing(listing)
        model.useSelectedListing()
        XCTAssertEqual(model.combineWarning, "This can't be undone.")
        model.combineSelection()

        XCTAssertEqual(received.compactMap { $0 }, [listing, listing])
        XCTAssertEqual(model.state, .done("Already matched; combined with your existing title."))
    }

    func testSkipConfirmsIdsOnlyEvenAfterCopyWasSelected() async {
        let listing = sourceManga("chosen", malID: 73)
        var received: Manga? = listing
        let model = LocalMatchViewModel(workID: id, work: fixtureWork, evidence: LocalTitleEvidence(items: []),
            searchCandidates: { _ in [self.candidate()] },
            searchSources: { _ in [self.outcome(.found([listing]))] },
            confirm: { _, _, _, _, _, remote in received = remote; return .confirmed(self.id) })

        await model.load()
        model.select(73)
        await model.confirmSelection()
        model.selectListing(listing)
        model.skipSource()

        XCTAssertNil(received)
        XCTAssertEqual(model.state, .done("Match confirmed."))
    }

    func testSkipThenCombineKeepsRemoteListingNil() async {
        let listing = sourceManga("chosen", malID: 73)
        var received: [Manga?] = []
        let model = LocalMatchViewModel(workID: id, work: fixtureWork, evidence: LocalTitleEvidence(items: []),
            searchCandidates: { _ in [self.candidate()] },
            searchSources: { _ in [self.outcome(.found([listing]))] },
            confirm: { _, _, _, _, combine, remote in
                received.append(remote)
                return combine ? .confirmed(self.id) : .combineRequired(incumbent: self.id,
                                                                         warning: "This can't be undone.")
            })

        await model.load()
        model.select(73)
        await model.confirmSelection()
        model.selectListing(listing)
        model.skipSource()
        model.combineSelection()

        XCTAssertEqual(received.count, 2)
        XCTAssertNil(received[0])
        XCTAssertNil(received[1])
        XCTAssertEqual(model.state, .done("Already matched; combined with your existing title."))
    }

    func testRefusalStaysOnReadingSourceStep() async {
        let refusal = "This title already uses a different MyAnimeList entry. Its current match has been kept."
        let model = LocalMatchViewModel(workID: id, work: fixtureWork, evidence: LocalTitleEvidence(items: []),
            searchCandidates: { _ in [self.candidate()] }, searchSources: { _ in [] },
            confirm: { _, _, _, _, _, _ in .failed(refusal) })
        await model.load()
        model.select(73)
        await model.confirmSelection()
        model.skipSource()

        XCTAssertEqual(model.state, .readingSource)
        XCTAssertEqual(model.completionMessage, refusal)
        XCTAssertNil(model.combineWarning)
    }

    private func sourceManga(_ id: String, malID: Int?) -> Manga {
        Manga(id: id, sourceId: "source-\(id)", title: "Title \(id)", description: "", status: "ongoing",
              year: nil, coverURL: nil, malId: malID)
    }

    private func outcome(_ result: SourceTitleSearch.Result) -> SourceTitleSearch.SourceOutcome {
        SourceTitleSearch.SourceOutcome(sourceId: "source", sourceName: "Source", result: result)
    }

    private func rowLabel(_ row: LocalMatchViewModel.SourceRow) -> String {
        guard case .listing(_, let label, _) = row else { return "" }
        return label
    }

    private func item(_ series: String, title: String?) -> LocalItemRecord {
        LocalItemRecord(itemId: "local", title: "Local", sourceFilename: "filename.cbz", sha256: "",
                        byteSize: 1, importedAt: Date(), chapters: [],
                        comicInfo: ComicInfo(series: series, title: title, number: "8", volume: "2",
                                             summary: nil, writer: nil, genres: [], frontCoverPageIndex: nil))
    }
}

@MainActor
private final class SourceSearchGate {
    private var hasEntered = false
    private var entryWaiters: [CheckedContinuation<Void, Never>] = []
    private var continuation: CheckedContinuation<[SourceTitleSearch.SourceOutcome], Never>?

    func search() async -> [SourceTitleSearch.SourceOutcome] {
        hasEntered = true
        entryWaiters.forEach { $0.resume() }
        entryWaiters.removeAll()
        return await withCheckedContinuation { continuation = $0 }
    }

    func waitUntilEntered() async {
        guard !hasEntered else { return }
        await withCheckedContinuation { entryWaiters.append($0) }
    }

    func resume(_ outcomes: [SourceTitleSearch.SourceOutcome]) {
        continuation?.resume(returning: outcomes)
        continuation = nil
    }
}

private enum TestFailure: Error { case network }
