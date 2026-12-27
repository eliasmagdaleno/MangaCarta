//
//  ChapterFillsTests.swift
//  EtokiTests
//
//  ADR-0035's numbering rule: which chapters of another Listing may fill a hole, and every kind of
//  disagreement that must leave the hole alone.
//

import XCTest
@testable import Etoki

final class ChapterFillsTests: XCTestCase {
    private let usual = ListingKey(sourceId: "one", mangaId: "title")

    private func chapters(_ numbers: [String], prefix: String = "", titles: [String: String] = [:]) -> [Chapter] {
        numbers.map { Chapter(id: prefix + $0, number: $0, title: titles[$0]) }
    }

    private func whole(_ range: ClosedRange<Int>, without missing: Set<Int> = []) -> [String] {
        range.filter { !missing.contains($0) }.map(String.init)
    }

    private func other(_ chapters: [Chapter], _ source: String = "two") -> ChapterFills.Candidate {
        .init(listing: ListingKey(sourceId: source, mangaId: "copy"), sourceName: source.capitalized, chapters: chapters)
    }

    private func filled(_ own: [Chapter], _ others: [Chapter]...) -> [String] {
        ChapterFills.plan(for: own, of: usual, from: others.map { other($0) }).chapters.map(\.chapter.number)
    }

    // MARK: - Filling

    func testWholeMissingChaptersAreFilledWithTheOtherListingsOwnChapters() throws {
        let plan = ChapterFills.plan(for: chapters(whole(1...20, without: [17, 19])), of: usual,
                                     from: [other(chapters(whole(1...20), prefix: "x"))])
        XCTAssertEqual(plan.chapters.map(\.chapter.id), ["x17", "x19"])
        XCTAssertEqual(Set(plan.chapters.map(\.listing)), [ListingKey(sourceId: "two", mangaId: "copy")])
        XCTAssertEqual(plan.chapters.first?.origin, "from Two")
        XCTAssertTrue(plan.refused.isEmpty)
    }

    /// The owner's own case: 17 and 19 missing around a chapter listed as 18.1.
    func testPartsBesideAHoleDoNotStopIt() {
        let own = chapters(whole(1...16) + ["18.1", "20", "21"])
        XCTAssertEqual(filled(own, chapters(whole(1...25))), ["17", "19"])
    }

    func testExtrasAndLaterChaptersAreLeftAlone() {
        let own = chapters(whole(1...20, without: [17]))
        XCTAssertEqual(filled(own, chapters(whole(1...22) + ["20.5"])), ["17"])
    }

    func testTheBestListingThatHasTheChapterIsUsedForEachNumber() {
        let own = chapters(whole(1...20, without: [15, 17]))
        let plan = ChapterFills.plan(for: own, of: usual, from: [
            other(chapters(whole(1...20, without: [15]), prefix: "a"), "first"),
            other(chapters(whole(1...20), prefix: "b"), "second"),
        ])
        XCTAssertEqual(plan.chapters.map(\.chapter.id), ["b15", "a17"])
        XCTAssertTrue(plan.refused.isEmpty)
    }

    func testAListWithoutHolesIsNeverChanged() {
        XCTAssertEqual(ChapterFills.plan(for: chapters(whole(1...20)), of: usual, from: [other(chapters(whole(1...30)))]),
                       ChapterFills())
    }

    func testFilesAndServersAreNeverFilled() {
        let own = chapters(whole(1...20, without: [17]))
        for source in [LocalSource.sourceID, "server:home"] {
            let listing = ListingKey(sourceId: source, mangaId: "title")
            XCTAssertTrue(ChapterFills.plan(for: own, of: listing, from: [other(chapters(whole(1...20)))]).chapters.isEmpty)
        }
    }

    // MARK: - Refusing

    func testANumberBothSidesOfTheHoleIsRequired() {
        let own = chapters(whole(1...20, without: [17]))
        XCTAssertEqual(filled(own, chapters(whole(1...20, without: [16]))), [])
        XCTAssertEqual(filled(own, chapters(whole(1...17))), [])
    }

    func testAPrologueNumberedDifferentlyIsRefused() {
        let own = chapters(whole(0...20, without: [17]))
        let plan = ChapterFills.plan(for: own, of: usual, from: [other(chapters(whole(1...21)))])
        XCTAssertEqual(plan, ChapterFills(chapters: [], refused: [17]))
        XCTAssertEqual(filled(own, chapters(whole(1...20))), [], "the same end can be one Source running late")
        XCTAssertEqual(filled(chapters(whole(1...20, without: [17])), chapters(whole(0...20))), [])
    }

    func testAnExtraThatMayHaveBeenGivenItsOwnNumberIsRefused() {
        let own = chapters(whole(1...20, without: [17]) + ["10.5"])
        XCTAssertEqual(filled(own, chapters(whole(1...21))), [])
        XCTAssertEqual(filled(own, chapters(whole(1...20))), ["17"], "the same end means the extra moved nothing")
        XCTAssertEqual(filled(own, chapters(whole(1...21) + ["10.5"])), ["17"], "both list the extra")
        XCTAssertEqual(filled(chapters(whole(1...20, without: [17]) + ["19.5"]), chapters(whole(1...21))), ["17"],
                       "an extra after the hole cannot move it")
        XCTAssertEqual(filled(chapters(whole(1...20, without: [17]) + ["16.5"]), chapters(whole(1...21))), [],
                       "their 17 may be our 16.5")
    }

    func testTheOtherListsExtrasCountToo() {
        XCTAssertEqual(filled(chapters(whole(1...21, without: [17])), chapters(whole(1...20) + ["10.5"])), [])
    }

    func testChaptersSplitIntoPartsAreRefused() {
        XCTAssertEqual(filled(chapters(whole(1...20, without: [17])), chapters(whole(1...40))), [])
        XCTAssertEqual(filled(chapters(whole(1...40, without: [7])), chapters(whole(1...20))), [])
        XCTAssertEqual(filled(chapters(whole(1...20, without: [17])), chapters(whole(1...29))), ["17"], "only ahead")
        XCTAssertEqual(filled(chapters(whole(1...20, without: [17])), chapters(whole(1...30))), [])
    }

    func testAListThatMostlySkipsIsRefused() {
        XCTAssertEqual(filled(chapters(whole(1...20, without: [17])), chapters(["1", "5", "9", "16", "17", "18", "20"])), [])
    }

    func testAnUnnumberedChapterInTheOtherListIsRefused() {
        XCTAssertEqual(filled(chapters(whole(1...20, without: [17])), chapters(whole(1...20) + ["Prologue"])), [])
        XCTAssertEqual(filled(chapters(whole(1...20, without: [17])), chapters(whole(1...20) + ["11-12"])), [])
    }

    func testAChapterInPartsIsNotAWholeChapter() {
        XCTAssertEqual(filled(chapters(whole(1...20, without: [17])),
                              chapters(whole(1...20, without: [17]) + ["17.1", "17.2"])), [])
    }

    func testTwoChaptersWithTheNumberMustBeTwoGroupsUploads() {
        func list(_ groups: [[String]?]) -> [Chapter] {
            chapters(whole(1...20, without: [17])) + groups.enumerated().map {
                Chapter(id: "x17-\($0.offset)", number: "17", title: nil, groups: $0.element)
            }
        }
        let own = chapters(whole(1...20, without: [17]))
        XCTAssertEqual(ChapterFills.plan(for: own, of: usual, from: [other(list([["A"], ["B"]]))]).chapters.map(\.chapter.id),
                       ["x17-0"])
        XCTAssertEqual(filled(own, list([nil, nil])), [], "a second season")
        XCTAssertEqual(filled(own, list([["A"], ["A"]])), [])
        XCTAssertEqual(filled(own, list([["A"], []])), [])
    }

    func testAChapterThatAlsoHoldsItsNeighbourIsRefused() {
        let own = chapters(whole(1...20, without: [17]))
        XCTAssertEqual(filled(own, chapters(whole(1...20), titles: ["17": "Chapters 17-18"])), [])
        XCTAssertEqual(filled(own, chapters(whole(1...20), titles: ["17": "Chapter 17"])), ["17"])
    }

    // MARK: - Titles

    func testATitleUnderAnotherNumberProvesAShift() {
        let own = chapters(whole(1...20, without: [17]), titles: ["5": "The Ball"])
        XCTAssertEqual(filled(own, chapters(whole(1...20), titles: ["6": "Chapter 6: The ball!"])), [])
        XCTAssertEqual(filled(own, chapters(whole(1...20), titles: ["17": "The Ball"])), [], "it would be read twice")
        XCTAssertEqual(filled(own, chapters(whole(1...20), titles: ["6": "A Dance"])), ["17"], "translations differ")
    }

    func testTitlesOnBothSidesSettleEveryOtherDoubt() {
        let own = chapters(whole(0...20, without: [17]) + ["10.5"], titles: ["15": "The Ball", "19": "Homecoming"])
        let far = whole(1...60)
        XCTAssertEqual(filled(own, chapters(far, titles: ["15": "The Ball", "19": "Homecoming"])), ["17"])
        XCTAssertEqual(filled(own, chapters(far, titles: ["15": "The Ball"])), [], "one side is not enough")
        XCTAssertEqual(filled(own, chapters(far, titles: ["19": "Homecoming"])), [])
        XCTAssertEqual(filled(own, chapters(far, titles: ["15": "The Ball", "19": "Homecoming", "21": "Prologue"])), ["17"])
    }

    func testOnlyTellingTitlesAreCompared() {
        XCTAssertEqual(ChapterNumbering.distinctive("Vol. 3 Chapter 17: The Ball"), "theball")
        XCTAssertEqual(ChapterNumbering.distinctive("Déjà Vu"), "dejavu")
        XCTAssertEqual(ChapterNumbering.distinctive("The Ball (2)"), "theball2")
        for title in [nil, "", "Chapter 17", "Extra 2", "Side Story", "17", "Ch. 5"] {
            XCTAssertNil(ChapterNumbering.distinctive(title), title ?? "nil")
        }
        let own = chapters(whole(1...20, without: [17]), titles: ["5": "Extra", "6": "Again", "7": "Again"])
        XCTAssertEqual(filled(own, chapters(whole(1...20), titles: ["9": "Extra", "10": "Again"])), ["17"])
    }

    // MARK: - The run

    func testTheRunPutsFillsInTheirPlacesAndKeepsTheSourcesOrder() {
        let own = chapters(whole(1...5, without: [3]))
        let fill = ListedChapter(chapter: Chapter(id: "4", number: "3", title: nil),
                                 listing: ListingKey(sourceId: "two", mangaId: "copy"), filledFrom: "Two")
        XCTAssertEqual(ListedChapter.run(own, of: usual, adding: [fill]).map(\.chapter.number), ["1", "2", "3", "4", "5"])
        XCTAssertEqual(ListedChapter.run(own.reversed(), of: usual, adding: [fill]).map(\.chapter.number),
                       ["5", "4", "3", "2", "1"])
        let odd = chapters(["2", "1", "?"])
        XCTAssertEqual(ListedChapter.run(odd, of: usual, adding: []).map(\.chapter), odd)
        XCTAssertEqual(Set(ListedChapter.run(own, of: usual, adding: [fill]).map(\.id)).count, 5,
                       "two Sources can use one id for different chapters")
    }
}
