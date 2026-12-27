//
//  ChapterGap.swift
//  Etoki
//
//  The whole chapter numbers a Source's list skips between two neighbouring chapters, so the card
//  between them can say so. A wrong warning is worse than none, so every doubt means no gap.
//

import Foundation

struct ChapterGap: Equatable {
    /// A longer jump is more likely a different numbering (dates, a side story at 1001) than a hole.
    static let longest = 100

    let missing: ClosedRange<Int>

    /// - Parameters:
    ///   - one, other: neighbours in reading order, either way round.
    ///   - chapters: the Source's whole list. It decides whether its numbers can be trusted.
    init?(between one: Chapter, and other: Chapter, in chapters: [Chapter], sourceID: String) {
        // Files and servers number by volume, file name or position (see `LocalSource`, `ServerSource`).
        guard sourceID != LocalSource.sourceID, !sourceID.hasPrefix("server:") else { return nil }
        guard let a = Self.whole(one), let b = Self.whole(other) else { return nil }
        let before = min(a, b), after = max(a, b)
        guard after - before > 1, after - before - 1 <= Self.longest else { return nil }
        let missing = (before + 1)...(after - 1)

        var present: Set<Int> = []
        for chapter in chapters {
            // A chapter with no usable number may be the one that looks missing.
            guard let number = Self.whole(chapter) else { return nil }
            present.insert(number)
            // "Chapters 10-11", listed as 10.
            if number == before || number == after, Self.names(missing, in: chapter.title) { return nil }
        }
        guard present.isDisjoint(with: missing) else { return nil }

        // When most steps skip numbers, the list counts something else, such as each volume's first chapter.
        let sorted = present.sorted()
        let steps = zip(sorted, sorted.dropFirst())
        guard steps.filter({ $1 - $0 > 1 }).count * 2 <= sorted.count - 1 else { return nil }

        self.missing = missing
    }

    var message: String {
        missing.count == 1
            ? "Chapter \(missing.lowerBound) is missing from this source's list."
            : "Chapters \(missing.lowerBound) to \(missing.upperBound) are missing from this source's list."
    }

    /// 10.5 counts as 10: a decimal is a part or an extra of its whole chapter, so 10 → 11.5 is no gap.
    /// Reads the whole string, as the reader's sort does; `ChapterOrdinal` would take "11-12" for 11.
    private static func whole(_ chapter: Chapter) -> Int? {
        guard chapter.number.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
              let value = Double(chapter.number), value < 1_000_000 else { return nil }
        return Int(value)
    }

    private static func names(_ missing: ClosedRange<Int>, in title: String?) -> Bool {
        guard let title else { return false }
        return title.split { !$0.isNumber }.compactMap { Int($0) }.contains(where: missing.contains)
    }
}
