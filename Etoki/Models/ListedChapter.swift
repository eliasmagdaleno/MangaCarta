//
//  ListedChapter.swift
//  Etoki
//
//  A chapter together with the Listing it must be read from (ADR-0035). A chapter id is unique only
//  inside its Listing, so wherever chapters of two Sources can meet, this is what is passed and compared.
//

import Foundation

struct ListedChapter: Identifiable, Equatable {
    struct Identity: Hashable {
        let listing: ListingKey
        let chapterID: String
    }

    let chapter: Chapter
    let listing: ListingKey
    /// The Source's name when this chapter fills a hole in the usual Source's list, otherwise `nil`.
    var filledFrom: String?

    var id: Identity { Identity(listing: listing, chapterID: chapter.id) }

    /// What every screen says about where a filled chapter came from.
    var origin: String? { filledFrom.map { "from \($0.isEmpty ? "another source" : $0)" } }

    /// The title as this chapter's own Listing, for anything that sends or stores the chapter's id.
    func manga(for usual: Manga) -> Manga {
        listing == ListingKey(usual) ? usual : usual.relisted(as: listing)
    }

    /// The usual list with the filled chapters in their places. A list with nothing to add keeps its own order;
    /// otherwise it is sorted the way the Source sorted it, which is safe because a list with a gap is fully numbered.
    static func run(_ chapters: [Chapter], of usual: ListingKey, adding fills: [ListedChapter]) -> [ListedChapter] {
        let own = chapters.map { ListedChapter(chapter: $0, listing: usual) }
        guard !fills.isEmpty else { return own }
        let numbers = own.compactMap { numericChapterValue($0.chapter.number) }
        return sortChapters(own + fills, descending: (numbers.first ?? 0) > (numbers.last ?? 0))
    }
}

/// `sortChapters` for chapters of more than one Source.
func sortChapters(_ chapters: [ListedChapter], descending: Bool) -> [ListedChapter] {
    sortByChapterNumber(chapters, descending: descending) { $0.chapter.number }
}
