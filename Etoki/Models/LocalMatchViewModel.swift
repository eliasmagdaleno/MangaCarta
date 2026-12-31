import Foundation

@MainActor
final class LocalMatchViewModel: ObservableObject {
    enum State: Equatable { case searching, results, readingSource, noConfidentMatch, failed(String), done(String) }

    enum SourceRow: Identifiable {
        case listing(Manga, label: String, enabled: Bool)
        case timedOut(sourceId: String, sourceName: String)
        case failed(sourceId: String, sourceName: String)

        var id: String {
            switch self {
            case .listing(let manga, _, _): return "\(manga.sourceId)-\(manga.id)"
            case .timedOut(let sourceId, _), .failed(let sourceId, _): return "\(sourceId)-failure"
            }
        }

        var isEnabled: Bool {
            guard case .listing(_, _, let enabled) = self else { return false }
            return enabled
        }
    }

    typealias CandidateSearch = (Work) async throws -> [MALEntityResolver.ScoredCandidate]
    typealias SourceSearch = ([String]) async -> [SourceTitleSearch.SourceOutcome]
    typealias ListingOwnership = (Int, Manga) -> LocalMatchingCoordinator.ListingOwnership
    typealias Confirm = (WorkID, ExternalIDs, String, [LocalMatchEvidence], Bool, Manga?) -> LocalMatchingCoordinator.Confirmation

    @Published private(set) var state: State = .searching
    @Published private(set) var candidates: [MALEntityResolver.ScoredCandidate] = []
    @Published private(set) var selectedID: Int?
    @Published private(set) var combineWarning: String?
    @Published private(set) var completionMessage: String?
    @Published private(set) var confirmation: LocalMatchingCoordinator.Confirmation?
    @Published private(set) var unreadableRatings = false
    @Published private(set) var sourceRows: [SourceRow] = []
    @Published private(set) var selectedListing: Manga?
    @Published private(set) var sourceSearchPending = false
    @Published var searchText: String

    private let workID: WorkID
    private let sourceWork: Work
    private let evidence: LocalTitleEvidence
    private let searchCandidates: CandidateSearch
    private let searchSources: SourceSearch
    private let listingOwnership: ListingOwnership
    private let confirmMatch: Confirm
    private var sourceSearchGeneration = 0
    private var dismissed = false
    private var confirmationPending = false
    private var pendingRemoteListing: Manga?

    init(workID: WorkID, work: Work, evidence: LocalTitleEvidence,
         searchCandidates: @escaping CandidateSearch, searchSources: @escaping SourceSearch = { _ in [] },
         listingOwnership: @escaping ListingOwnership = { _, _ in .linkable }, confirm: @escaping Confirm) {
        self.workID = workID
        self.sourceWork = work
        self.evidence = evidence
        self.searchCandidates = searchCandidates
        self.searchSources = searchSources
        self.listingOwnership = listingOwnership
        self.confirmMatch = confirm
        self.searchText = evidence.titles.joined(separator: "\n")
    }

    func load() async { await search(using: evidence.titles, includeEvidence: true) }

    func searchAgain() async {
        let titles = searchText.split(whereSeparator: \.isNewline).map(String.init)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        await search(using: titles, includeEvidence: false)
    }

    func select(_ malID: Int) {
        guard selectedID != malID else { return }
        selectedID = malID
        if state == .readingSource {
            sourceSearchGeneration += 1
            sourceSearchPending = false
            sourceRows = []
            selectedListing = nil
            pendingRemoteListing = nil
            state = .results
        }
    }
    func selectListing(_ manga: Manga) {
        guard sourceRows.contains(where: { row in
            guard case .listing(let offered, _, let enabled) = row else { return false }
            return enabled && offered == manga
        }) else { return }
        selectedListing = manga
    }
    func dismiss() {
        sourceRows = []; selectedListing = nil; unreadableRatings = false
        dismissed = true
        sourceSearchGeneration += 1
        sourceSearchPending = false
    }
    func cancelCombine() { combineWarning = nil; confirmationPending = false }
    func providerTitle(for candidate: MALEntityResolver.ScoredCandidate) -> String {
        candidate.titles.first ?? candidate.matchedTitle
    }

    func confirmSelection() async {
        guard state == .results, let selectedID,
              let candidate = candidates.first(where: { $0.malID == selectedID }) else { return }
        selectedListing = nil
        pendingRemoteListing = nil
        sourceRows = []
        unreadableRatings = false
        state = .readingSource
        sourceSearchPending = true
        sourceSearchGeneration += 1
        let generation = sourceSearchGeneration
        await loadSources(for: candidate, generation: generation)
    }

    func skipSource() {
        pendingRemoteListing = nil
        confirmMatchSelection(remoteListing: nil, combine: false)
    }
    func useSelectedListing() {
        guard let selectedListing else { return }
        pendingRemoteListing = selectedListing
        confirmMatchSelection(remoteListing: selectedListing, combine: false)
    }
    func combineSelection() { confirmMatchSelection(remoteListing: pendingRemoteListing, combine: true) }

    static func unmatchConfirmationMessage(for record: LocalMatchRecord?) -> String {
        let base = "Your local chapters and read history stay on this device. This stops future progress sync for this match."
        guard let record, record.localWorkID != record.originalLocalWorkID else { return base }
        return base + " This does not separate the combined titles."
    }

    private func search(using titles: [String], includeEvidence: Bool) async {
        selectedID = nil
        combineWarning = nil
        completionMessage = nil
        state = .searching
        var query = sourceWork
        if includeEvidence { evidence.appending(to: &query) } else { query.knownTitles = [] }
        for title in titles { query.noteTitle(title) }
        do {
            candidates = try await searchCandidates(query)
            state = candidates.isEmpty ? .noConfidentMatch : .results
        } catch {
            candidates = []
            state = .failed("Couldn't search right now")
        }
    }

    private func loadSources(for candidate: MALEntityResolver.ScoredCandidate, generation: Int) async {
        let outcomes = await searchSources(candidate.titles)
        guard !dismissed, generation == sourceSearchGeneration, state == .readingSource else { return }
        sourceSearchPending = false
        unreadableRatings = outcomes.contains { $0.unreadableRatings }
        var rows: [SourceRow] = []
        for outcome in outcomes {
            switch outcome.result {
            case .found(let mangas):
                for manga in mangas where manga.malId == nil || manga.malId == candidate.malID {
                    let ownership = listingOwnership(candidate.malID, manga)
                    let label: String
                    let enabled: Bool
                    switch ownership {
                    case .linkable:
                        label = manga.malId == candidate.malID ? "Same MyAnimeList entry" : ""
                        enabled = true
                    case .alreadyLinked:
                        label = "Already linked"
                        enabled = false
                    case .ownedByOtherWork(let title):
                        label = "Already in your library as \(title)"
                        enabled = false
                    case .conflictingRetainedMALID:
                        label = "This title already uses a different MyAnimeList entry. Its current match has been kept."
                        enabled = false
                    }
                    rows.append(.listing(manga, label: label, enabled: enabled))
                }
            case .timedOut: rows.append(.timedOut(sourceId: outcome.sourceId, sourceName: outcome.sourceName))
            case .failed: rows.append(.failed(sourceId: outcome.sourceId, sourceName: outcome.sourceName))
            }
        }
        sourceRows = rows
    }

    private func confirmMatchSelection(remoteListing: Manga?, combine: Bool) {
        guard state == .readingSource, !confirmationPending, let selectedID,
              let candidate = candidates.first(where: { $0.malID == selectedID }) else { return }
        confirmationPending = true
        sourceSearchGeneration += 1
        sourceSearchPending = false
        completionMessage = nil
        let evidence = [LocalMatchEvidence(titleSpelling: candidate.matchedTitle,
                                           candidateID: String(candidate.malID), score: candidate.score)]
        let result = confirmMatch(workID, ExternalIDs(mal: candidate.malID, anilist: nil),
                                  providerTitle(for: candidate), evidence, combine, remoteListing)
        confirmation = result
        switch result {
        case .confirmed:
            let message = combine
                ? "Already matched; combined with your existing title."
                : "Match confirmed."
            completionMessage = message
            state = .done(message)
        case .combineRequired(_, let warning):
            confirmationPending = false
            combineWarning = warning
        case .failed(let message):
            confirmationPending = false
            completionMessage = message
        }
    }
}
