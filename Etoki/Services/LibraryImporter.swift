//
//  LibraryImporter.swift
//  Etoki
//
//  Adds the titles a reader accepted from their MyAnimeList list, and takes them back (ADR-0036).
//
//  **It only adds.** A title already in the Library is left exactly as it is. An import is not
//  reading either, so nothing here goes through `HistoryStore.record`, the one door progress sync,
//  the reading log and analytics listen at.
//

import Foundation

/// One title the reader accepted, with its chapter list already loaded.
struct LibraryImportAcceptance {
    let malID: Int
    let status: LibraryImportStatus
    let manga: Manga
    /// The whole list, for the unread count and the first update check.
    let chapters: [Chapter]
    let chaptersToMark: [Chapter]
}

enum LibraryImportOutcome: Equatable {
    case added
    case alreadySaved
    /// The reader or the Source has said this Listing is a different title.
    case refused
}

struct LibraryImportUndo: Equatable {
    let removedCount: Int
    /// Titles read, moved or changed since, by name. They stay.
    let kept: [String]
}

@MainActor
final class LibraryImporter: ObservableObject {
    /// What undoing would take back, or `nil` when there is nothing to undo.
    @Published private(set) var receipt: LibraryImportReceipt?

    private let library: LibraryStore
    private let works: WorkStore
    private let history: HistoryStore
    private let updates: UpdateStateStore
    private let registry: SourceRegistry
    private let counts: ListingCountCache
    private let file: LibraryImportReceiptFile
    /// Whether the reader made some other choice for the title: a cover, a Source, a saved chapter.
    private let isCustomized: (WorkID?, ListingKey) -> Bool
    private let now: () -> Date

    init(library: LibraryStore, works: WorkStore, history: HistoryStore, updates: UpdateStateStore,
         registry: SourceRegistry, counts: ListingCountCache, directory: URL,
         isCustomized: @escaping (WorkID?, ListingKey) -> Bool = { _, _ in false },
         now: @escaping () -> Date = Date.init) {
        self.library = library; self.works = works; self.history = history; self.updates = updates
        self.registry = registry; self.counts = counts; self.isCustomized = isCustomized; self.now = now
        file = LibraryImportReceiptFile(directory: directory)
        receipt = file.read()
    }

    // MARK: - What is already here

    /// Every saved Listing, worked out once for a whole list instead of once per title.
    func savedListings() -> Set<ListingKey> {
        Set(library.items.map { ListingKey(sourceId: $0.sourceId ?? LegacySourceID.unattributed, mangaId: $0.id) })
    }

    func isSaved(malID: Int, in saved: Set<ListingKey>) -> Bool {
        guard let id = works.workId(externalId: ExternalIDs(mal: malID, anilist: nil)) else { return false }
        return isSaved(id, in: saved)
    }

    func isSaved(_ listing: ListingKey, in saved: Set<ListingKey>) -> Bool {
        saved.contains(listing) || works.workId(for: listing).map { isSaved($0, in: saved) } ?? false
    }

    private func isSaved(_ work: WorkID, in saved: Set<ListingKey>) -> Bool {
        works.work(work)?.listings.contains(where: saved.contains) ?? false
    }

    /// Whether the reader or the Source has said this Listing is not that MyAnimeList title.
    func contradicts(_ listing: ListingKey, malID: Int) -> Bool {
        if let owner = works.workId(for: listing), let known = works.work(owner)?.externalIds.mal, known != malID { return true }
        guard let incumbent = works.workId(externalId: ExternalIDs(mal: malID, anilist: nil)) else { return false }
        return works.work(incumbent)?.removedListings.contains { $0.key == listing } ?? false
    }

    // MARK: - Adding

    /// Adds these titles. The receipt is written first: without a way back there is no import.
    func add(_ accepted: [LibraryImportAcceptance], run: UUID) throws -> [LibraryImportOutcome] {
        var saved = savedListings()
        var claimed = Set<Int>()
        var outcomes: [LibraryImportOutcome] = []
        var chosen: [LibraryImportAcceptance] = []
        for item in accepted {
            let key = ListingKey(item.manga)
            if isSaved(key, in: saved) || isSaved(malID: item.malID, in: saved) || claimed.contains(item.malID) {
                outcomes.append(.alreadySaved)
            } else if contradicts(key, malID: item.malID) {
                outcomes.append(.refused)
            } else {
                outcomes.append(.added)
                chosen.append(item)
                saved.insert(key); claimed.insert(item.malID)
            }
        }
        guard !chosen.isEmpty else { return outcomes }

        var next = receipt.flatMap { $0.run == run ? $0 : nil } ?? LibraryImportReceipt(run: run, date: now(), titles: [])
        let collections = collectionIDs(for: chosen, receipt: &next)
        let titles = chosen.map { planned($0, collectionID: collections[$0.status] ?? LibraryCollection.readingID) }
        next.titles += titles
        do {
            try file.write(next)
        } catch {
            if next.createdCollectionID != receipt?.createdCollectionID, let id = next.createdCollectionID {
                library.deleteCustomCollection(id: id)
            }
            throw error
        }
        receipt = next

        for (item, title) in zip(chosen, titles) { link(item, title) }
        history.addImportedMarks(titles.flatMap(\.marks))
        library.addImported(zip(chosen, titles).map { item, title in
            LibraryItem(id: item.manga.id, title: item.manga.title, coverURL: item.manga.coverURL,
                        chapterNumbers: item.chapters.map(\.number), sourceId: item.manga.sourceId,
                        collectionIds: [title.collectionID])
        })
        works.flush()
        updates.flush()
        return outcomes
    }

    private func collectionIDs(for chosen: [LibraryImportAcceptance],
                               receipt: inout LibraryImportReceipt) -> [LibraryImportStatus: String] {
        var ids: [LibraryImportStatus: String] = [:]
        for status in Set(chosen.map(\.status)) {
            if let id = status.systemCollectionID { ids[status] = id; continue }
            guard let collection = library.collectionForImport(named: status.title) else { continue }
            ids[status] = collection.id
            if collection.isNew { receipt.createdCollectionID = collection.id }
        }
        return ids
    }

    /// Everything the import will do to one title, worked out before any of it happens.
    private func planned(_ item: LibraryImportAcceptance, collectionID: String) -> LibraryImportReceipt.Title {
        let key = ListingKey(item.manga)
        let owner = works.workId(for: key)
        let work = (owner ?? works.workId(externalId: ExternalIDs(mal: item.malID, anilist: nil))).flatMap(works.work)
        let readNumbers = history.readChapterNumbers(for: key)
        let readOrdinals = history.readOrdinals(forListings: (work?.listings ?? []) + [key])
        var seen = Set<String>()
        let unread = item.chaptersToMark.filter { chapter in
            !readNumbers.contains(chapter.number) && seen.insert(chapter.id).inserted
                && ChapterOrdinal.parse(chapter.number).map { !readOrdinals.contains($0) } ?? false
        }
        return LibraryImportReceipt.Title(
            listing: key, name: item.manga.title, collectionID: collectionID, addedAt: now(),
            chapterIDs: unread.map(\.id), chapterNumbers: unread.map(\.number),
            otherMarkCount: history.readMarks(on: key).count,
            listingCount: (work?.listings.count ?? 0) + (owner == nil ? 1 : 0), addedListing: owner == nil,
            recordedMALID: recordsMALID(item, owner: owner) && work?.externalIds.mal == nil ? item.malID : nil)
    }

    /// The reader's own servers are kept out of outside catalogues, so their titles get no id. Neither
    /// does one whose id would join two titles the app already keeps apart: undo could not split them.
    private func recordsMALID(_ item: LibraryImportAcceptance, owner: WorkID?) -> Bool {
        guard registry.permitsExternalMatching(sourceID: item.manga.sourceId) else { return false }
        guard let owner else { return true }
        let ids = ExternalIDs(mal: item.malID, anilist: nil)
        return (works.workId(externalId: ids) ?? owner) == owner && works.canConfirmExternalIds(ids, on: owner)
    }

    private func link(_ item: LibraryImportAcceptance, _ title: LibraryImportReceipt.Title) {
        let owner = works.workId(for: title.listing)
        // With the id, a new Listing joins the Work that already has it, as saving a title does.
        let work = works.mint(from: item.manga.settingMALID(recordsMALID(item, owner: owner) ? item.malID : nil))
        counts.record(FulfillmentRouter.distinctChapterCount(item.chapters), for: title.listing)
        guard registry.source(id: title.listing.sourceId)?.participatesInUpdates == true else { return }
        // The list just loaded is the title's first check. That raises nothing, and the Source is
        // not asked for hundreds of lists again the next time the app opens.
        updates.absorbBaseline(workId: work, listing: title.listing, rawNumbers: item.chapters.map(\.number), now: now())
    }

    // MARK: - Undo

    /// Takes back what the last import added, and nothing else.
    func undo() -> LibraryImportUndo {
        guard let receipt else { return LibraryImportUndo(removedCount: 0, kept: []) }
        let saved = savedListings()
        let (untouched, changed) = receipt.titles.reduce(into: ([LibraryImportReceipt.Title](), [LibraryImportReceipt.Title]())) {
            if isUntouched($1, in: saved) { $0.0.append($1) } else { $0.1.append($1) }
        }
        let keys = Set(untouched.map(\.listing))
        library.removeImported(keys)
        history.removeImportedMarks(untouched.reduce(into: Set<ReadMark>()) { $0.formUnion($1.marks) })
        for title in untouched {
            // The id first: the Work goes with its last Listing.
            if let id = title.recordedMALID, let work = works.workId(for: title.listing) {
                works.removeExternalIds(ExternalIDs(mal: id, anilist: nil), from: work)
            }
            if title.addedListing { works.removeListing(title.listing) }
        }
        if let id = receipt.createdCollectionID, library.items(in: id).isEmpty,
           library.collections.first(where: { $0.id == id })?.name == LibraryImportStatus.completedCollectionName {
            library.deleteCustomCollection(id: id)
        }
        works.flush()
        updates.flush()
        file.delete()
        self.receipt = nil
        return LibraryImportUndo(removedCount: saved.intersection(keys).count, kept: changed.map(\.name))
    }

    /// True while the title is exactly as the import left it. Any doubt keeps the title.
    private func isUntouched(_ title: LibraryImportReceipt.Title, in saved: Set<ListingKey>) -> Bool {
        let workID = works.workId(for: title.listing)
        let listings = workID.flatMap(works.work)?.listings ?? [title.listing]
        if let item = library.item(for: title.listing) {
            guard item.collectionIds == [title.collectionID], !item.isPinned else { return false }
        } else if listings.contains(where: saved.contains) {
            return false // Moved to another Source.
        }
        let wasRead = history.entries.contains { entry in
            entry.updatedAt >= title.addedAt
                && listings.contains { $0.mangaId == entry.mangaId && (entry.sourceId ?? $0.sourceId) == $0.sourceId }
        }
        let marks = title.marks
        let current = history.readMarks(on: title.listing)
        return !wasRead && listings.count == title.listingCount
            && current.count == title.otherMarkCount + marks.count && marks.isSubset(of: current)
            && !isCustomized(workID, title.listing)
    }
}
