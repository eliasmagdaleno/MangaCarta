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
            confirm: { _, _, title, values, _ in
                providerTitle = title
                recorded = values
                return .confirmed(self.id)
            })

        await model.load()
        model.select(73)
        model.confirmSelection()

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
            }, confirm: { _, _, _, _, _ in .confirmed(self.id) })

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
            }, confirm: { _, _, _, _, _ in .confirmed(self.id) })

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
            confirm: { _, _, _, _, _ in confirmations += 1; return .confirmed(self.id) })
        await model.load()
        model.select(73)
        model.confirmSelection()
        model.confirmSelection()

        XCTAssertEqual(model.state, .done("Match confirmed."))
        XCTAssertEqual(confirmations, 1)
    }

    func testNoResultAndSearchErrorDoNotConfirm() async {
        var confirmations = 0
        let empty = LocalMatchViewModel(workID: id, work: fixtureWork,
            evidence: LocalTitleEvidence(items: []), searchCandidates: { _ in [] },
            confirm: { _, _, _, _, _ in confirmations += 1; return .confirmed(self.id) })
        await empty.load()
        XCTAssertEqual(empty.state, .noConfidentMatch)
        empty.confirmSelection()
        XCTAssertEqual(confirmations, 0)

        let failed = LocalMatchViewModel(workID: id, work: fixtureWork,
            evidence: LocalTitleEvidence(items: []), searchCandidates: { _ in throw TestFailure.network },
            confirm: { _, _, _, _, _ in confirmations += 1; return .confirmed(self.id) })
        await failed.load()
        XCTAssertEqual(failed.state, .failed("Couldn't search right now"))
        XCTAssertEqual(confirmations, 0)
    }

    func testCombineWarningCancelDoesNotWriteAndCombinePassesTrue() async {
        var combineFlags: [Bool] = []
        let model = LocalMatchViewModel(workID: id, work: fixtureWork,
            evidence: LocalTitleEvidence(items: []), searchCandidates: { _ in [self.candidate()] },
            confirm: { _, _, _, _, combine in
                combineFlags.append(combine)
                return combine
                    ? .confirmed(self.id)
                    : .combineRequired(incumbent: self.id, warning: "This can't be undone.")
            })
        await model.load()
        model.select(73)
        model.confirmSelection()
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
            confirm: { _, _, _, _, _ in .failed("Couldn’t save this match. Try again.") })
        await model.load()
        model.select(73)
        model.confirmSelection()
        XCTAssertEqual(model.confirmation, .failed("Couldn’t save this match. Try again."))
        XCTAssertEqual(model.completionMessage, "Couldn’t save this match. Try again.")
    }

    func testRetainedMALRefusalRemainsVisibleWithCandidatesAndNoCombineWarning() async {
        let refusal = "This title already uses a different MyAnimeList entry. Its current match has been kept."
        let model = LocalMatchViewModel(workID: id, work: fixtureWork,
            evidence: LocalTitleEvidence(items: []), searchCandidates: { _ in [self.candidate()] },
            confirm: { _, _, _, _, _ in .failed(refusal) })
        await model.load()
        model.select(73)
        model.confirmSelection()

        XCTAssertEqual(model.confirmation, .failed(refusal))
        XCTAssertEqual(model.state, .results)
        XCTAssertEqual(model.completionMessage, refusal)
        XCTAssertNil(model.combineWarning)
        XCTAssertEqual(model.selectedID, 73)
        XCTAssertEqual(model.candidates.count, 1)
    }

    private func item(_ series: String, title: String?) -> LocalItemRecord {
        LocalItemRecord(itemId: "local", title: "Local", sourceFilename: "filename.cbz", sha256: "",
                        byteSize: 1, importedAt: Date(), chapters: [],
                        comicInfo: ComicInfo(series: series, title: title, number: "8", volume: "2",
                                             summary: nil, writer: nil, genres: [], frontCoverPageIndex: nil))
    }
}

private enum TestFailure: Error { case network }
