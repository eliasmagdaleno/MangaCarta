import Foundation

@MainActor
final class LocalMatchViewModel: ObservableObject {
    enum State: Equatable { case searching, results, noConfidentMatch, failed(String) }

    typealias CandidateSearch = (Work) async throws -> [MALEntityResolver.ScoredCandidate]
    typealias Confirm = (WorkID, ExternalIDs, String, [LocalMatchEvidence], Bool) -> LocalMatchingCoordinator.Confirmation

    @Published private(set) var state: State = .searching
    @Published private(set) var candidates: [MALEntityResolver.ScoredCandidate] = []
    @Published private(set) var selectedID: Int?
    @Published private(set) var combineWarning: String?
    @Published private(set) var completionMessage: String?
    @Published private(set) var confirmation: LocalMatchingCoordinator.Confirmation?
    @Published var searchText: String

    private let workID: WorkID
    private let sourceWork: Work
    private let evidence: LocalTitleEvidence
    private let searchCandidates: CandidateSearch
    private let confirmMatch: Confirm

    init(workID: WorkID, work: Work, evidence: LocalTitleEvidence,
         searchCandidates: @escaping CandidateSearch, confirm: @escaping Confirm) {
        self.workID = workID
        self.sourceWork = work
        self.evidence = evidence
        self.searchCandidates = searchCandidates
        self.confirmMatch = confirm
        self.searchText = evidence.titles.joined(separator: "\n")
    }

    func load() async { await search(using: evidence.titles) }

    func searchAgain() async {
        let titles = searchText.split(whereSeparator: \.isNewline).map(String.init)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        await search(using: titles)
    }

    func select(_ malID: Int) { selectedID = malID }
    func cancelCombine() { combineWarning = nil }

    func confirmSelection() { confirmSelection(combine: false) }
    func combineSelection() { confirmSelection(combine: true) }

    static func unmatchConfirmationMessage(for record: LocalMatchRecord?) -> String {
        let base = "Your local chapters and read history stay on this device. This stops future progress sync for this match."
        guard let record, record.localWorkID != record.originalLocalWorkID else { return base }
        return base + " This does not separate the combined Works."
    }

    private func search(using titles: [String]) async {
        selectedID = nil
        combineWarning = nil
        completionMessage = nil
        state = .searching
        var query = sourceWork
        evidence.appending(to: &query)
        for title in titles { query.noteTitle(title) }
        do {
            candidates = try await searchCandidates(query)
            state = candidates.isEmpty ? .noConfidentMatch : .results
        } catch {
            candidates = []
            state = .failed("Couldn't search right now")
        }
    }

    private func confirmSelection(combine: Bool) {
        guard let selectedID,
              let candidate = candidates.first(where: { $0.malID == selectedID }) else { return }
        let evidence = [LocalMatchEvidence(titleSpelling: candidate.matchedTitle,
                                           candidateID: String(candidate.malID), score: candidate.score)]
        let result = confirmMatch(workID, ExternalIDs(mal: candidate.malID, anilist: nil),
                                  candidate.matchedTitle, evidence, combine)
        confirmation = result
        switch result {
        case .confirmed:
            completionMessage = combine
                ? "Already matched; combined with your existing title."
                : "Match confirmed."
        case .combineRequired(_, let warning):
            combineWarning = warning
        case .failed(let message):
            completionMessage = message
        }
    }
}
