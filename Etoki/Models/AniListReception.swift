import Foundation

/// What AniList's members make of a title: their average score and the reviews most of them found
/// helpful. Read by MyAnimeList id, for a screen the reader has open, and never written to a Work.
struct AniListReception: Equatable, Sendable {
    /// Out of 100. Nil until enough members have scored the title.
    let averageScore: Int?
    let scoredBy: Int
    let isAdult: Bool
    let reviews: [Review]

    struct Review: Equatable, Identifiable, Sendable {
        let id: Int
        /// The writer's own one-line summary. The full text stays on AniList.
        let summary: String
        let score: Int?
        let author: String?
        let helpful: Int
        let votes: Int
        let url: URL
    }

    /// Reviews of an adult title follow the "Show adult content" switch.
    func visibleReviews(showAdultContent: Bool) -> [Review] {
        isAdult && !showAdultContent ? [] : reviews
    }
}

/// One site's score as it is shown and read aloud.
struct TitleScore: Equatable, Identifiable {
    let site: String
    let value: String
    let outOf: Int
    let count: Int?

    var id: String { site }

    var countText: String? {
        guard let count, count > 0 else { return nil }
        return count == 1 ? "1 rating" : "\(count.formatted(.number.notation(.compactName))) ratings"
    }

    var accessibilityLabel: String {
        ["\(site), \(value) out of \(outOf)", countText].compactMap { $0 }.joined(separator: ", ")
    }

    /// A site with no score is left out: nothing scored is not a score of zero.
    static func scores(mal: MyAnimeListMangaDetail?, aniList: AniListReception?) -> [TitleScore] {
        var scores: [TitleScore] = []
        if let mean = mal?.mean, mean > 0 {
            scores.append(TitleScore(site: "MyAnimeList", value: mean.formatted(.number.precision(.fractionLength(2))),
                                     outOf: 10, count: mal?.numScoringUsers))
        }
        if let average = aniList?.averageScore, average > 0 {
            scores.append(TitleScore(site: "AniList", value: average.formatted(), outOf: 100, count: aniList?.scoredBy))
        }
        return scores
    }
}
