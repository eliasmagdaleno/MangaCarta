//
//  ChapterFills.swift
//  Etoki
//
//  Which chapters of a title's other Listings fill the holes in the usual one (ADR-0035), and the rule
//  that decides whether two lists count chapters the same way. A wrong chapter is worse than none, so
//  every doubt means no fill.
//

import Foundation

struct ChapterFills: Equatable {
    /// Another Listing's whole chapter list, best Listing first.
    struct Candidate {
        let listing: ListingKey
        let sourceName: String
        let chapters: [Chapter]
    }

    var chapters: [ListedChapter] = []
    /// Missing numbers another Listing has, but counts differently. The card says so.
    var refused: Set<Int> = []

    static func plan(for chapters: [Chapter], of usual: ListingKey, from others: [Candidate]) -> ChapterFills {
        var fills = ChapterFills()
        for gap in ChapterGap.all(in: chapters, sourceID: usual.sourceId) {
            let usable = others.map { ($0, ChapterNumbering.agrees(chapters, $0.chapters, around: gap)) }
            for number in gap.missing {
                for (other, agrees) in usable {
                    if agrees, let chapter = ChapterNumbering.only(number, in: other.chapters, around: gap) {
                        fills.chapters.append(ListedChapter(chapter: chapter, listing: other.listing,
                                                            filledFrom: other.sourceName))
                        fills.refused.remove(number)
                        break
                    }
                    if other.chapters.contains(where: { ChapterOrdinal.parse($0.number)?.value == Decimal(number) }) {
                        fills.refused.insert(number)
                    }
                }
            }
        }
        return fills
    }
}

/// Whether two lists of the same title give the chapters around a gap the same numbers.
///
/// A number is wrong only when something before it was counted differently: the start, an extra or a part
/// given a whole number, or a list that counts something else. Each check looks for one of those.
enum ChapterNumbering {
    static func agrees(_ usual: [Chapter], _ other: [Chapter], around gap: ChapterGap) -> Bool {
        let before = gap.missing.lowerBound - 1, after = gap.missing.upperBound + 1
        guard let mine = List(usual), let theirs = List(other),
              theirs.numbers.contains(before), theirs.numbers.contains(after),
              !ChapterGap.mostlySkips(theirs.numbers) else { return false }

        // The same title under two numbers proves a shift. The same titles on both sides prove there is none.
        let shared = mine.titles.compactMap { title, number in theirs.titles[title].map { (number, $0) } }
        guard shared.allSatisfy({ $0 == $1 }) else { return false }
        if shared.contains(where: { $0.0 <= before }), shared.contains(where: { $0.0 >= after }) { return true }

        // A prologue numbered 0 in one list and 1 in the other.
        if mine.first <= 1, theirs.first <= 1, mine.first != theirs.first { return false }
        // An extra or a part that one list may have given a whole number, moving everything after it.
        if mine.surplus(through: before) != theirs.surplus(through: before), mine.last != theirs.last { return false }
        // Chapters split in two, or seasons that start again.
        let ends = [mine.last, theirs.last].sorted()
        return ends[1] * 2 < ends[0] * 3
    }

    /// The one chapter with this number, or `nil` when there is none or it is unclear which is meant.
    /// Several groups' uploads of one chapter are the same chapter; the first is taken.
    static func only(_ number: Int, in chapters: [Chapter], around gap: ChapterGap) -> Chapter? {
        let matches = chapters.filter { ChapterOrdinal.parse($0.number)?.value == Decimal(number) }
        guard let first = matches.first else { return nil }
        if matches.count > 1 {
            // A second season's 17 has no other group's name on it.
            let groups = matches.compactMap(\.groups).filter { !$0.isEmpty }
            guard Set(groups).count == matches.count else { return nil }
        }
        // "Chapters 17-18" would show 18 twice.
        let neighbours = [gap.missing.lowerBound - 1, gap.missing.upperBound + 1] + gap.missing.filter { $0 != number }
        guard !neighbours.contains(where: { ChapterGap.names($0...$0, in: first.title) }) else { return nil }
        return first
    }

    /// A list reduced to what the rule compares.
    private struct List {
        let numbers: Set<Int>
        let first: Int
        let last: Int
        /// Titles that appear under one number only, reduced to letters and digits.
        let titles: [String: Int]
        private let entries: [Int: Set<ChapterOrdinal>]

        /// `nil` when any chapter has no usable number: it could be the one that shifts the rest.
        init?(_ chapters: [Chapter]) {
            var entries: [Int: Set<ChapterOrdinal>] = [:]
            var titled: [String: Set<Int>] = [:]
            for chapter in chapters {
                guard let number = ChapterGap.whole(chapter), let ordinal = ChapterOrdinal.parse(chapter.number)
                else { return nil }
                entries[number, default: []].insert(ordinal)
                if let title = ChapterNumbering.distinctive(chapter.title) { titled[title, default: []].insert(number) }
            }
            numbers = Set(entries.keys)
            guard let first = numbers.min(), let last = numbers.max() else { return nil }
            self.first = first
            self.last = last
            self.entries = entries
            titles = titled.compactMapValues { $0.count == 1 ? $0.first : nil }
        }

        /// How many entries beyond one each number has, up to `limit`: 10 and 10.5, or 10.1 and 10.2, are one extra.
        func surplus(through limit: Int) -> [Int: Int] {
            entries.filter { $0.key <= limit && $0.value.count > 1 }.mapValues { $0.count - 1 }
        }
    }

    private static let common: Set<String> = ["extra", "extras", "bonus", "omake", "special", "sidestory", "interlude",
                                              "chapter", "untitled", "notice", "announcement"]

    /// A title that can tell one chapter from another: "Chapter 17: The Ball" is "theball", and "Extra 2" is nothing.
    static func distinctive(_ title: String?) -> String? {
        guard let title else { return nil }
        let plain = title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: #"^\s*((vol|volume|ch|chapter|ep|episode)\b\.?\s*[0-9.]+[\s:\-–—.]*)+"#, with: "",
                                  options: [.regularExpression, .caseInsensitive])
        let letters = plain.filter(\.isLetter)
        guard letters.count >= 4, !common.contains(String(letters)) else { return nil }
        return String(plain.filter { $0.isLetter || $0.isNumber })
    }
}
