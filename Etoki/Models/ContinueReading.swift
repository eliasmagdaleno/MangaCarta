//
//  ContinueReading.swift
//  Etoki
//
//  Chooses what Home's "Continue reading" card offers. Pure apart from the stores it reads,
//  so the choice is unit-tested without a view.
//

import Foundation

/// The one title Home offers to resume.
struct ContinueReading: Equatable {
    enum Step: Equatable {
        /// Mid-chapter: the reader reopens exactly where it stopped.
        case resume
        /// The last chapter opened is finished and this later one is known and unread. Its
        /// chapter id is not known here, so the title page opens rather than the reader.
        case next(chapter: ChapterOrdinal)
    }

    let entry: ReadingEntry
    let step: Step

    /// Titles looked at before giving up, newest first. Home redraws on every recorded page,
    /// and a title last opened this many titles ago is not what "continue" means.
    static let searchLimit = 20

    /// The most recently read title that still has something to read, or nil.
    ///
    /// Only each title's newest entry counts: an older half-read chapter of a title that has
    /// since moved on is not where the reader stopped. Titles whose Source is gone are passed
    /// over, because Continue could not open them. A finished chapter counts only when a later
    /// unread one is already known; Home does not ask a Source.
    @MainActor
    static func choose(history: HistoryStore, works: WorkStore, library: LibraryStore,
                       updates: UpdateStateStore, registry: SourceRegistry) -> ContinueReading? {
        var seenWorks: Set<WorkID> = []
        var seenListings: Set<ListingKey> = []
        for entry in history.entries {
            guard seenListings.count < searchLimit else { return nil }
            let listing = ListingKey(entry.asManga)
            guard seenListings.insert(listing).inserted else { continue }
            let workID = works.workId(for: listing)
            if let workID, !seenWorks.insert(workID).inserted { continue }
            guard registry.source(for: entry.asManga) != nil else { continue }

            if !entry.isComplete { return ContinueReading(entry: entry, step: .resume) }

            let listings = workID.flatMap { works.work($0)?.listings } ?? [listing]
            var known = workID.flatMap { updates.state(for: $0)?.frontier.known } ?? []
            for item in library.items where listings.contains(
                ListingKey(sourceId: item.sourceId ?? LegacySourceID.unattributed, mangaId: item.id)) {
                known.formUnion((item.chapterNumbers ?? []).compactMap(ChapterOrdinal.parse))
            }
            guard let finished = ChapterOrdinal.parse(entry.chapterNumber) else { continue }
            let read = history.readOrdinals(forListings: listings)
            if let next = known.filter({ $0 > finished && !read.contains($0) }).min() {
                return ContinueReading(entry: entry, step: .next(chapter: next))
            }
        }
        return nil
    }

    /// Where the reader is, in words: "Chapter 3, page 12 of 24".
    var detail: String {
        switch step {
        case .resume:
            guard entry.pageCount > 0 else { return "Chapter \(entry.chapterNumber)" }
            return "Chapter \(entry.chapterNumber), page \(entry.page + 1) of \(entry.pageCount)"
        case .next(let chapter):
            return "Finished chapter \(entry.chapterNumber). Chapter \(chapter.value.description) is next."
        }
    }

    var actionTitle: String {
        switch step {
        case .resume: return "Continue"
        case .next: return "Open title"
        }
    }

    /// How much of the chapter is read, 0...1, by the same rule as the title page's button.
    /// Nil when no page has loaded yet, and between chapters.
    var progress: Double? {
        guard step == .resume else { return nil }
        return continueProgress(action: .cont(entry.asChapter, position: entry.position), entry: entry)
    }
}
