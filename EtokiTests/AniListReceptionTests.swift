import Foundation
import Testing
@testable import Etoki

@Suite("AniList scores and reviews")
struct AniListReceptionTests {
    private static let json = Data("""
    {"data":{"Media":{"isAdult":false,"averageScore":92,
      "stats":{"scoreDistribution":[{"score":90,"amount":20},{"score":100,"amount":55}]},
      "reviews":{"nodes":[
        {"id":1,"summary":" Worth it ","score":95,"rating":7,"ratingAmount":9,
         "siteUrl":"https://anilist.co/review/1","private":false,"user":{"name":"reader"}},
        {"id":2,"summary":"Hidden","siteUrl":"https://anilist.co/review/2","private":true,"user":null},
        {"id":3,"summary":"  ","siteUrl":"https://anilist.co/review/3","private":false},
        {"id":4,"summary":"Elsewhere","siteUrl":"https://example.com/review/4","private":false}
      ]}}}}
    """.utf8)

    private static func api(_ data: Data, status: Int = 200) -> AniListAPI {
        AniListAPI(transport: { request in
            (data, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        })
    }

    @Test func readsTheScoreAndOnlyReviewsItCanShow() async throws {
        let reception = try await Self.api(Self.json).reception(malId: 2)
        #expect(reception.averageScore == 92)
        #expect(reception.scoredBy == 75)
        #expect(reception.reviews == [.init(id: 1, summary: "Worth it", score: 95, author: "reader", helpful: 7, votes: 9,
                                            url: URL(string: "https://anilist.co/review/1")!)])
    }

    @Test func aTitleNobodyScoredStillDecodes() async throws {
        let data = Data(#"{"data":{"Media":{"isAdult":null,"averageScore":null,"stats":null,"reviews":null}}}"#.utf8)
        let reception = try await Self.api(data).reception(malId: 2)
        #expect(reception == AniListReception(averageScore: nil, scoredBy: 0, isAdult: false, reviews: []))
        #expect(TitleScore.scores(mal: nil, aniList: reception).isEmpty)
    }

    @Test func reviewsOfAnAdultTitleFollowTheSwitch() {
        let reception = Self.reception(isAdult: true)
        #expect(reception.visibleReviews(showAdultContent: false).isEmpty)
        #expect(reception.visibleReviews(showAdultContent: true).count == 1)
        #expect(Self.reception(isAdult: false).visibleReviews(showAdultContent: false).count == 1)
    }

    @Test func eachSiteKeepsItsOwnScale() {
        var detail = MyAnimeListMangaDetail(id: 2, title: "Title", synopsis: nil, mainPicture: nil, genres: nil,
                                            relatedManga: nil, recommendations: nil)
        #expect(TitleScore.scores(mal: detail, aniList: nil).isEmpty)
        detail.mean = 9.4
        detail.numScoringUsers = 1
        let scores = TitleScore.scores(mal: detail, aniList: Self.reception())
        #expect(scores.map(\.site) == ["MyAnimeList", "AniList"])
        #expect(scores.map(\.outOf) == [10, 100])
        #expect(scores[0].value == 9.4.formatted(.number.precision(.fractionLength(2))))
        #expect(scores[0].countText == "1 rating")
    }

    @Test func myAnimeListScoresDecodeAndOldRecordsStillDo() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let new = try decoder.decode(MyAnimeListMangaDetail.self,
                                     from: Data(#"{"id":2,"title":"T","mean":9.47,"num_scoring_users":390000}"#.utf8))
        #expect(new.mean == 9.47)
        #expect(new.numScoringUsers == 390_000)
        #expect(try decoder.decode(MyAnimeListMangaDetail.self, from: Data(#"{"id":2,"title":"T"}"#.utf8)).mean == nil)
    }

    @Test func askingAgainWithinTheHourAsksNothing() async {
        let calls = Calls()
        let cache = AniListReceptionCache { _ in await calls.add(); return Self.reception() }
        let start = Date(timeIntervalSince1970: 0)
        #expect(await cache.reception(malID: 2, now: start) == Self.reception())
        _ = await cache.reception(malID: 2, now: start.addingTimeInterval(3_599))
        #expect(await calls.count == 1)
        _ = await cache.reception(malID: 2, now: start.addingTimeInterval(3_600))
        #expect(await calls.count == 2)
    }

    @Test func aMissingTitleIsRememberedButAFailureIsNot() async {
        for (error, expected) in [(AniListError.notFound, 1), (.rateLimited, 2)] {
            let calls = Calls()
            let cache = AniListReceptionCache { _ in await calls.add(); throw error }
            #expect(await cache.reception(malID: 2) == nil)
            #expect(await cache.reception(malID: 2) == nil)
            #expect(await calls.count == expected)
        }
    }

    private actor Calls {
        private(set) var count = 0
        func add() { count += 1 }
    }

    private static func reception(isAdult: Bool = false) -> AniListReception {
        AniListReception(averageScore: 84, scoredBy: 10, isAdult: isAdult,
                         reviews: [.init(id: 1, summary: "Good", score: nil, author: nil, helpful: 0, votes: 0,
                                         url: URL(string: "https://anilist.co/review/1")!)])
    }
}
