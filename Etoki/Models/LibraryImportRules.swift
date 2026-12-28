//
//  LibraryImportRules.swift
//  Etoki
//
//  What an import from MyAnimeList decides without a screen or a network (ADR-0036): which titles it
//  offers, where each one goes, and which chapters it marks as read.
//

import Foundation

/// The five places a title can be on a MyAnimeList list.
enum LibraryImportStatus: String, CaseIterable, Identifiable {
    case reading
    case onHold = "on_hold"
    case planned = "plan_to_read"
    case completed
    case dropped

    static let selectedAtFirst: Set<LibraryImportStatus> = [.reading, .onHold, .planned]
    /// Etoki has no built-in collection for finished titles, so an import makes this one.
    static let completedCollectionName = "Completed"

    var id: Self { self }

    var title: String {
        switch self {
        case .reading: return "Reading"
        case .onHold: return "On Hold"
        case .planned: return "Planned"
        case .completed: return Self.completedCollectionName
        case .dropped: return "Dropped"
        }
    }

    /// `nil` for the one status without a built-in collection.
    var systemCollectionID: String? {
        switch self {
        case .reading: return LibraryCollection.readingID
        case .onHold: return LibraryCollection.onHoldID
        case .planned: return LibraryCollection.plannedID
        case .dropped: return LibraryCollection.droppedID
        case .completed: return nil
        }
    }
}

/// The reader's list, sorted into what an import can offer.
struct LibraryImportList: Equatable {
    struct Title: Equatable, Identifiable {
        let entry: MALListEntry
        let status: LibraryImportStatus
        var id: Int { entry.malID }
    }

    let titles: [Title]
    let novelCount: Int
    let isCutShort: Bool
    /// Whether anything was on the list at all, before titles were left out.
    let isEmpty: Bool

    init(_ list: MALList, showAdultContent: Bool) {
        // Anything MyAnimeList does not call safe is left out, a missing rating included, as
        // details for imported files do.
        let allowed = list.entries.filter { showAdultContent || $0.nsfw == .white }
        let comics = allowed.filter { !MyAnimeListManga.isNovel(mediaType: $0.mediaType) }
        titles = comics.compactMap { entry in LibraryImportStatus(rawValue: entry.status).map { Title(entry: entry, status: $0) } }
        novelCount = allowed.count - comics.count
        isCutShort = list.isCutShort
        isEmpty = list.entries.isEmpty
    }

    func count(_ status: LibraryImportStatus) -> Int { titles.filter { $0.status == status }.count }
}

/// What "read up to 45" means for one Source's chapter list.
enum LibraryImportMarks: Equatable {
    /// Nothing was read, by MyAnimeList's count of chapters.
    case nothing
    case upTo([Chapter])
    /// The Source's numbers end before the reader did, so the reader decides. `numbered` is every
    /// chapter that would be marked.
    case endsEarly(last: ChapterOrdinal?, numbered: [Chapter])

    static func plan(chaptersRead: Int, chapters: [Chapter]) -> LibraryImportMarks {
        guard chaptersRead > 0 else { return .nothing }
        let limit = ChapterOrdinal(value: Decimal(chaptersRead))
        // A chapter without a number is never marked: nothing says it was read.
        let numbered = chapters.compactMap { chapter in ChapterOrdinal.parse(chapter.number).map { (chapter, $0) } }
        let last = numbered.map(\.1).max()
        guard let last, last >= limit else { return .endsEarly(last: last, numbered: numbered.map(\.0)) }
        return .upTo(numbered.filter { $0.1 <= limit }.map(\.0))
    }

    func chapters(markingAnyway: Bool) -> [Chapter] {
        switch self {
        case .nothing: return []
        case .upTo(let chapters): return chapters
        case .endsEarly(_, let numbered): return markingAnyway ? numbered : []
        }
    }
}

extension MALListEntry {
    /// Every name MyAnimeList has for the title, its own first.
    var spellings: [String] {
        ([title, alternativeTitles?.en] + (alternativeTitles?.synonyms ?? []) + [alternativeTitles?.ja])
            .compactMap { $0 }.filter { !$0.isEmpty }
    }

    /// The names worth asking a Source for. Each one can be a request, and a title may have a dozen.
    var searchSpellings: [String] {
        var seen = Set<String>()
        return Array(spellings.filter { seen.insert(MALTitleMatcher.normalize($0)).inserted }.prefix(4))
    }
}
