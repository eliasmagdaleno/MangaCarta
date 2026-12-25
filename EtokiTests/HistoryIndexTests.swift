import Foundation
import Testing
@testable import Etoki

/// Read state is looked up by title. These compare it with the plain definition, written out again
/// here, over a mixed history: legacy records with no Source, unfinished chapters, and imported
/// chapters whose number is only a guess.
@MainActor
struct HistoryIndexTests {
    private struct Generator: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state ^ (state >> 29)
        }
    }

    private static let sources: [String?] = ["a", "b", LocalSource.sourceID, nil]

    private func store(entries: [ReadingEntry], marks: [ReadMark]) throws -> HistoryStore {
        let defaults = TestDefaults("HistoryIndexTests").defaults
        defaults.set(try JSONEncoder().encode(entries), forKey: "history.entries")
        defaults.set(try JSONEncoder().encode(marks), forKey: "history.readMarks")
        return HistoryStore(defaults: defaults, authoritativeLocalChapter: { !$0.hasSuffix("3") })
    }

    private func entry(_ title: String, _ chapter: String, _ number: String, source: String?, isComplete: Bool) -> ReadingEntry {
        ReadingEntry(id: UUID(), mangaId: title, mangaTitle: title, coverURL: nil, chapterId: chapter, chapterNumber: number,
                     page: isComplete ? 9 : 2, pageCount: 10, updatedAt: Date(), sourceId: source)
    }

    private func expectSameAnswers(_ history: HistoryStore, titles: [String]) {
        for title in titles {
            for source in ["a", "b", LocalSource.sourceID] {
                let listing = ListingKey(sourceId: source, mangaId: title)
                let entries = history.entries.filter { $0.mangaId == title }
                let marks = history.readMarks.filter { $0.mangaId == title }
                let read = Set(entries.filter { ($0.sourceId ?? source) == source && $0.isComplete }.map(\.chapterNumber))
                    .union(marks.filter { ($0.sourceId ?? source) == source }.map(\.chapterNumber))
                #expect(history.readChapterNumbers(for: listing) == read)

                let ids = entries.map { ($0.chapterNumber, $0.chapterId) } + marks.map { ($0.chapterNumber, $0.chapterId) }
                let known = read.filter { number in
                    source != LocalSource.sourceID || ids.contains { $0.0 == number && !$0.1.hasSuffix("3") }
                }
                #expect(history.readOrdinals(forListings: [listing]) == Set(known.compactMap(ChapterOrdinal.parse)))
            }
        }
    }

    @Test(arguments: [1, 2, 3, 4, 5] as [UInt64])
    func answersMatchThePlainDefinition(seed: UInt64) throws {
        var random = Generator(state: seed)
        let titles = (0..<6).map { "title-\($0)" }
        let numbers = (0..<8).map { ["1", "01", "2", "2.5", "3", "Extra", "", "7"][$0] }
        let entries = (0..<80).map { _ in
            entry(titles.randomElement(using: &random)!, "c\(Int.random(in: 0..<30, using: &random))",
                  numbers.randomElement(using: &random)!, source: Self.sources.randomElement(using: &random)!,
                  isComplete: Bool.random(using: &random))
        }
        let marks = (0..<120).map { _ in
            ReadMark(mangaId: titles.randomElement(using: &random)!, chapterId: "c\(Int.random(in: 0..<30, using: &random))",
                     chapterNumber: numbers.randomElement(using: &random)!, sourceId: Self.sources.randomElement(using: &random)!)
        }
        expectSameAnswers(try store(entries: entries, marks: marks), titles: titles)
    }

    @Test func answersFollowEveryChange() throws {
        let history = try store(entries: [], marks: [])
        let manga = Manga(id: "title-0", sourceId: "a", title: "A", description: "", status: "", year: nil, coverURL: nil, malId: nil)
        let chapters = (1...3).map { Chapter(id: "c\($0)", number: "\($0)", title: nil) }
        let listing = ListingKey(manga)
        #expect(history.readChapterNumbers(for: listing).isEmpty)
        history.markRead(manga: manga, chapters: chapters)
        #expect(history.readChapterNumbers(for: listing) == ["1", "2", "3"])
        history.markUnread(manga: manga, chapter: chapters[1])
        #expect(history.readChapterNumbers(for: listing) == ["1", "3"])
        history.record(manga: manga, chapter: chapters[1], position: ReadingPosition(page: 0), pageCount: 2)
        #expect(!history.isRead(chapters[1], in: manga))
        history.record(manga: manga, chapter: chapters[1], position: ReadingPosition(page: 1), pageCount: 2)
        #expect(history.isRead(chapters[1], in: manga))
        #expect(history.readChapterNumbers(for: listing) == ["1", "2", "3"])
    }

    /// 100 titles with 200 read chapters each. Scanning everything per chapter took 30 seconds.
    @Test func aLargeHistoryStaysQuick() throws {
        let marks = (0..<100).flatMap { title in
            (0..<200).map { ReadMark(mangaId: "title-\(title)", chapterId: "\(title)-\($0)", chapterNumber: "\($0)", sourceId: "a") }
        }
        let history = try store(entries: [], marks: marks)
        let clock = ContinuousClock()
        let time = clock.measure {
            for title in 0..<100 {
                #expect(history.readOrdinals(forListings: [ListingKey(sourceId: "a", mangaId: "title-\(title)")]).count == 200)
            }
        }
        #expect(time < .seconds(2), "took \(time)")
    }
}
