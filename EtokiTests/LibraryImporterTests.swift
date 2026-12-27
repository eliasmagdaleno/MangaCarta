import Foundation
import Testing
@testable import Etoki

/// Adding an import and taking it back, on the app's real object graph.
@MainActor
final class LibraryImporterTests {
    private struct Site: MangaSource {
        var id = "site"
        var name: String { id }
        var participatesInExternalMatching = true
        func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
        func mangaDetail(id: String) async throws -> MangaDetail { throw URLError(.badURL) }
        func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
        func chapters(mangaId: String) async throws -> [Chapter] { [] }
        func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
    }

    private let suite = TestDefaults("LibraryImporterTests")
    private let folder = TestDirectory("LibraryImporterTests")
    private let app: AppComposition
    private var importer: LibraryImporter { app.libraryImporter }
    private let run = UUID()
    private static let aniListUser = MALUserIdentity(id: 7, name: "Fixture Reader", pictureURL: nil)

    init() {
        let (credentials, preferences) = AppComposition.seededMALAccount(.signedIn)
        let aniList = AniListCredentialStore(data: MALInMemoryCredentialDataStore(), marker: MALInMemoryInstallationMarkerStore())
        try? aniList.save(AniListCredential(token: "fixture", expiresAt: .distantFuture, user: Self.aniListUser))
        app = AppComposition(defaults: suite.defaults, directory: folder.url, malCredentials: credentials,
                             malPreferences: preferences, aniListCredentials: aniList,
                             registry: SourceRegistry(sources: [Site(), Site(id: "server", participatesInExternalMatching: false)],
                                                      defaults: suite.defaults),
                             listingCountDirectory: folder.url.appendingPathComponent("counts"))
    }

    deinit { suite.remove(); folder.remove() }

    private func manga(_ id: String, source: String = "site") -> Manga {
        Manga(id: id, sourceId: source, title: "Title \(id)", description: "", status: "", year: nil, coverURL: nil, malId: nil)
    }

    private func item(_ mal: Int, _ manga: Manga, status: LibraryImportStatus = .reading, chapters: Int = 5,
                      read: Int = 3) -> LibraryImportAcceptance {
        let list = (1...chapters).map { Chapter(id: "\(manga.id)-\($0)", number: "\($0)", title: nil) }
        return LibraryImportAcceptance(malID: mal, status: status, manga: manga, chapters: list, chaptersToMark: Array(list.prefix(read)))
    }

    private struct Snapshot: Equatable {
        let items: [LibraryItem], collections: [LibraryCollection], marks: Set<ReadMark>, entries: [ReadingEntry]
        let listings: Set<ListingKey>, ids: [Int]
    }

    private struct WorksFile: Decodable { let works: [Work] }

    private func savedWorks(_ store: WorkStore) -> [Work] {
        store.flush()
        let data = (try? Data(contentsOf: folder.url.appendingPathComponent("works.json"))) ?? Data()
        return (try? JSONDecoder().decode(WorksFile.self, from: data))?.works ?? []
    }

    private func snapshot() -> Snapshot {
        let works = savedWorks(app.works)
        return Snapshot(items: app.library.items, collections: app.library.collections, marks: Set(app.history.readMarks),
                        entries: app.history.entries, listings: Set(works.flatMap(\.listings)),
                        ids: works.compactMap(\.externalIds.mal).sorted())
    }

    @Test func addsTheTitleItsCollectionAndItsMarks() throws {
        #expect(try importer.add([item(10, manga("a"), status: .onHold)], run: run) == [.added])
        let key = ListingKey(manga("a"))
        #expect(app.library.item(for: key)?.collectionIds == [LibraryCollection.onHoldID])
        #expect(app.history.readChapterNumbers(for: key) == ["1", "2", "3"])
        #expect(app.works.workId(for: key).flatMap(app.works.work)?.externalIds.mal == 10)
        #expect(app.history.entries.isEmpty)
    }

    @Test func nothingIsSentToATracker() throws {
        // As the app does at launch. Without it both queues refuse everything and prove nothing.
        app.account.restore()
        app.aniListAccount.restore()
        func queued() -> [Int] {
            [("mal-progress-outbox", AppComposition.malUITestProfile.id), ("anilist-progress-outbox", Self.aniListUser.id)].map {
                let summary = MALProgressOutbox(directory: folder.url, name: $0.0).summary(userID: $0.1)
                return summary.pending + summary.blocked + summary.deferred
            }
        }
        _ = try importer.add((1...30).map { item($0, manga("m\($0)")) }, run: run)
        #expect(queued() == [0, 0])
        #expect(app.history.entries.isEmpty)
        // The same accounts do queue a chapter that is really read.
        app.history.record(manga: manga("m1"), chapter: Chapter(id: "m1-4", number: "4", title: nil),
                           position: ReadingPosition(page: 0), pageCount: 1)
        #expect(queued() == [1, 1])
    }

    @Test func importingTwiceChangesNothing() throws {
        let items = [item(10, manga("a")), item(11, manga("b"), status: .completed)]
        _ = try importer.add(items, run: run)
        let before = snapshot()
        #expect(try importer.add(items, run: UUID()) == [.alreadySaved, .alreadySaved])
        #expect(snapshot() == before)
        #expect(importer.receipt?.titles.count == 2)
    }

    @Test func aSavedTitleKeepsItsPlaceAndProgress() throws {
        let saved = manga("a")
        app.library.toggleCollection(for: saved, collectionId: LibraryCollection.droppedID)
        app.history.markRead(manga: saved, chapter: Chapter(id: "a-5", number: "5", title: nil))
        let work = app.works.mint(from: saved)
        _ = app.works.setExternalIds(ExternalIDs(mal: 10, anilist: nil), on: work)
        let before = snapshot()
        // The same Listing, and the same title found somewhere else.
        #expect(try importer.add([item(10, saved, read: 1), item(10, manga("other"))], run: run) == [.alreadySaved, .alreadySaved])
        #expect(snapshot() == before)
        #expect(importer.receipt == nil)
    }

    @Test func undoPutsEverythingBack() throws {
        let earlier = manga("read-before")
        app.history.markRead(manga: earlier, chapter: Chapter(id: "read-before-1", number: "1", title: nil))
        _ = app.works.mint(from: earlier)
        let before = snapshot()
        _ = try importer.add([item(10, manga("a")), item(11, manga("b"), status: .completed), item(12, earlier)], run: run)
        #expect(app.history.readMarks.count == 9)
        #expect(app.library.collections.count == before.collections.count + 1)
        #expect(importer.undo() == LibraryImportUndo(removedCount: 3, kept: []))
        #expect(snapshot() == before)
        #expect(importer.undo().removedCount == 0)
        #expect(LibraryImportReceiptFile(directory: folder.url).read() == nil)
    }

    @Test func undoKeepsWhatTheReaderTouched() throws {
        let names = ["read", "marked", "unmarked", "moved", "pinned", "linked", "plain"]
        _ = try importer.add(names.enumerated().map { item($0 + 1, manga($1)) }, run: run)
        func chapter(_ id: String, _ number: Int) -> Chapter { Chapter(id: "\(id)-\(number)", number: "\(number)", title: nil) }
        app.history.record(manga: manga("read"), chapter: chapter("read", 4), position: ReadingPosition(page: 0), pageCount: 9)
        app.history.markRead(manga: manga("marked"), chapter: chapter("marked", 5))
        app.history.markUnread(manga: manga("unmarked"), chapter: chapter("unmarked", 1))
        app.library.toggleCollection(for: manga("moved"), collectionId: LibraryCollection.plannedID)
        app.library.setPinned(true, for: try #require(app.library.item(for: ListingKey(manga("pinned")))))
        let work = try #require(app.works.workId(for: ListingKey(manga("linked"))))
        _ = app.works.addListing(manga("elsewhere", source: "server"), to: work, recordExternalIds: false)
        let undone = importer.undo()
        #expect(undone.removedCount == 1)
        #expect(Set(undone.kept) == Set(names.dropLast().map { "Title \($0)" }))
        #expect(Set(app.library.items.map(\.id)) == Set(names.dropLast()))
        #expect(app.history.readMarks.contains { $0.mangaId == "marked" && $0.chapterNumber == "1" })
    }

    @Test func undoKeepsACompletedCollectionTheReaderUses() throws {
        _ = try importer.add([item(10, manga("a"), status: .completed)], run: run)
        let made = try #require(app.library.collections.first { $0.name == LibraryImportStatus.completedCollectionName })
        app.library.toggleCollection(for: manga("mine"), collectionId: made.id)
        #expect(importer.undo() == LibraryImportUndo(removedCount: 1, kept: []))
        #expect(app.library.collections.contains { $0.id == made.id })
        #expect(app.library.items(in: made.id).map(\.id) == ["mine"])
    }

    @Test func undoKeepsACompletedCollectionFromBeforeTheImport() throws {
        app.library.addCustomCollection(name: "completed")
        let before = app.library.collections
        _ = try importer.add([item(10, manga("a"), status: .completed)], run: run)
        #expect(app.library.collections == before)
        #expect(importer.undo().removedCount == 1)
        #expect(app.library.collections == before)
    }

    @Test func undoWorksAfterReopeningTheApp() throws {
        _ = try importer.add([item(10, manga("a"))], run: run)
        app.history.flush()
        let again = AppComposition(defaults: suite.defaults, directory: folder.url,
                                   registry: SourceRegistry(sources: [Site()], defaults: suite.defaults),
                                   listingCountDirectory: folder.url.appendingPathComponent("counts"))
        #expect(again.libraryImporter.undo().removedCount == 1)
        #expect(again.library.items.isEmpty)
        #expect(again.history.readMarks.isEmpty)
        #expect(savedWorks(again.works).isEmpty)
    }

    @Test func withoutAWayBackNothingIsAdded() throws {
        try FileManager.default.createDirectory(at: LibraryImportReceiptFile(directory: folder.url).url, withIntermediateDirectories: true)
        let before = snapshot()
        #expect(throws: (any Error).self) { try importer.add([item(10, manga("a"), status: .completed)], run: run) }
        #expect(snapshot() == before)
    }

    @Test func updatesStaysQuiet() throws {
        _ = try importer.add([item(10, manga("a"))], run: run)
        let work = try #require(app.works.workId(for: ListingKey(manga("a"))))
        let state = try #require(app.updates.state(for: work))
        #expect(state.hasBaseline && state.newlyDiscovered.isEmpty)
    }

    /// Read before and checked before, but not in the Library when the import finds it.
    @Test func chaptersSinceAnOldCheckAreNotNews() throws {
        let work = app.works.mint(from: manga("a"))
        let key = ListingKey(manga("a"))
        _ = app.updates.absorb(workId: work, listing: key, rawNumbers: ["1"])
        #expect(app.updates.absorb(workId: work, listing: key, rawNumbers: ["1", "2"]).count == 1)
        #expect(try importer.add([item(10, manga("a"))], run: run) == [.added])
        let state = try #require(app.updates.state(for: work))
        #expect(state.newlyDiscovered.isEmpty)
        #expect(state.frontier.known.count == 5)
    }

    @Test func theNotificationQuestionWaits() throws {
        var asked = 0
        app.library.configureLibraryBecameNonEmpty { asked += 1 }
        app.library.holdFirstSavePrompt()
        _ = try importer.add([item(10, manga("a")), item(11, manga("b"))], run: run)
        #expect(asked == 0)
        app.library.releaseFirstSavePrompt()
        app.library.releaseFirstSavePrompt()
        #expect(asked == 1)
    }

    @Test func aServerTitleGetsNoMyAnimeListID() throws {
        #expect(try importer.add([item(10, manga("a", source: "server"))], run: run) == [.added])
        #expect(savedWorks(app.works).map(\.externalIds.mal) == [nil])
    }

    @Test func aListingKnownAsAnotherTitleIsRefused() throws {
        let work = app.works.mint(from: manga("a"))
        _ = app.works.setExternalIds(ExternalIDs(mal: 99, anilist: nil), on: work)
        #expect(try importer.add([item(10, manga("a"))], run: run) == [.refused])
        #expect(app.library.items.isEmpty)
    }

    /// Kept small: tests share the main actor, and thousands of titles starve the ones with deadlines.
    @Test func manyGroupsAreOneImportToUndo() throws {
        let items = (1...300).map { item($0, manga("m\($0)"), chapters: 40, read: 30) }
        for group in stride(from: 0, to: items.count, by: 25) {
            _ = try importer.add(Array(items[group..<min(group + 25, items.count)]), run: run)
        }
        #expect(app.library.items.count == 300)
        #expect(app.history.readMarks.count == 9000)
        #expect(importer.undo().removedCount == 300)
        #expect(app.history.readMarks.isEmpty)
    }
}
