import Foundation

enum SourceMatchGrader {
    static func grade(referenceMALID: Int?, spellings: [String], candidate: Manga,
                      matcher: MALTitleMatcher = .init()) -> AddSourceGrade {
        if let candidateMALID = candidate.malId, let referenceMALID {
            return candidateMALID == referenceMALID ? .sameEntry : .differentEntry
        }
        let score = matcher.rankedScores(
            sourceTitles: spellings,
            candidates: [(id: candidate.id, titles: [candidate.title] + (candidate.altTitles ?? []))]
        ).first?.score ?? 0
        return score >= matcher.acceptanceThreshold ? .likely : .ungraded
    }
}

/// Which search result a title may be matched to. Moving titles and importing them share this rule,
/// and each decides what the reader still has to confirm.
enum SourceMatchVerdict: Equatable {
    /// The Source gave the same MyAnimeList id, and nothing else fits.
    case sure(ListingKey)
    /// One result has a close title and none has a different id.
    case close(ListingKey)
    /// More than one could be right.
    case several
    case none

    /// `isAvailable` is false for a result that belongs to another title or was removed from this one.
    static func choose(from rows: [AddSourceRow], isAvailable: (AddSourceRow) -> Bool) -> SourceMatchVerdict {
        let usable = rows.filter { ($0.grade == .sameEntry || $0.grade == .likely) && isAvailable($0) }
        guard let only = usable.first else { return .none }
        guard usable.count == 1 else { return .several }
        if only.grade == .sameEntry { return .sure(only.id) }
        return rows.contains { $0.grade == .differentEntry } ? .several : .close(only.id)
    }
}
