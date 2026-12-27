import Foundation

/// Snapshot revisions let a main-actor consumer retry after a deletion or import that ran
/// while it was waiting to resume. No actor hop occurs between validation and catalog edits.
final class LocalCatalogRevision: @unchecked Sendable {
    private let lock = NSLock()
    private var revision = 0
    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return revision
    }
    func advance() {
        lock.lock()
        defer { lock.unlock() }
        revision += 1
    }
}

struct LocalRegistrationSnapshot: Sendable {
    let revision: Int
    let metadata: LocalItemRecord?
    let numbers: [String]
    let cover: URL?
    let importedRecordExists: Bool
}

extension LocalLibraryStore {
    func registrationSnapshot(mangaID: String, importedItemID: String? = nil) -> LocalRegistrationSnapshot {
        let metadata = seriesMetadata(for: mangaID)
        return LocalRegistrationSnapshot(revision: catalogRevision.value, metadata: metadata,
                                         numbers: chapters(forMangaID: mangaID).map(\.number),
                                         cover: metadata.flatMap { coverURL(itemId: $0.itemId) },
                                         importedRecordExists: importedItemID.map { record(itemId: $0) != nil } ?? false)
    }
}

@MainActor
struct LocalImportRegistrar {
    let library: LibraryStore
    let works: WorkStore?
    let readingModes: ReadingModeStore?
    var details: LocalDetailsStore?

    func register(_ record: LocalItemRecord, in store: LocalLibraryStore) async {
        let mangaID = Self.mangaID(for: record)
        while true {
            let snapshot = await store.registrationSnapshot(mangaID: mangaID, importedItemID: record.itemId)
            guard snapshot.revision == store.catalogRevision.value else { continue }
            // The imported record or the whole series may have been deleted during the hop.
            guard snapshot.importedRecordExists else { return }
            update(mangaID: mangaID, snapshot: snapshot, allowInsert: true)
            if let mode = record.comicInfo?.readingMode,
               let workID = works?.workId(for: ListingKey(sourceId: LocalSource.sourceID, mangaId: mangaID)) {
                readingModes?.seed(mode, for: workID)
            }
            return
        }
    }

    /// Shows the title as the file and the reader's corrections now say it, or drops it when its
    /// last file is gone.
    func refresh(mangaID: String, in store: LocalLibraryStore) async {
        while true {
            let snapshot = await store.registrationSnapshot(mangaID: mangaID)
            guard snapshot.revision == store.catalogRevision.value else { continue }
            if snapshot.metadata != nil {
                // An in-flight import registers its own new title. Deletion never resurrects one.
                update(mangaID: mangaID, snapshot: snapshot, allowInsert: false)
            } else {
                if let item = library.item(for: ListingKey(sourceId: LocalSource.sourceID, mangaId: mangaID)) {
                    library.toggle(Manga(id: item.id, sourceId: LocalSource.sourceID, title: item.title,
                                         description: "", status: "completed", year: nil, coverURL: item.coverURL, malId: nil))
                }
                works?.removeListing(ListingKey(sourceId: LocalSource.sourceID, mangaId: mangaID))
                details?.remove(mangaID)
            }
            return
        }
    }

    nonisolated static func mangaID(for record: LocalItemRecord) -> String {
        LocalSeriesIdentity.normalizedSeries(record.comicInfo?.series).map(LocalSeriesIdentity.seriesID) ?? record.itemId
    }

    private func update(mangaID: String, snapshot: LocalRegistrationSnapshot, allowInsert: Bool) {
        guard let metadata = snapshot.metadata else { return }
        let manga = Manga(id: mangaID, sourceId: LocalSource.sourceID,
                          title: details?[mangaID]?.title ?? metadata.comicInfo?.series ?? metadata.title,
                          description: metadata.comicInfo?.summary ?? "", status: "completed",
                          year: nil, coverURL: snapshot.cover, malId: nil)
        if library.contains(manga) {
            library.updateLocalItem(id: mangaID, title: manga.title, coverURL: snapshot.cover, chapterNumbers: snapshot.numbers)
        } else if allowInsert {
            library.toggle(manga)
            library.setChapterNumbers(snapshot.numbers, for: mangaID)
        }
    }
}
