import Testing
import Foundation
@testable import MangaCarta

@Suite("LocalLibraryDeletionTests")
struct LocalLibraryDeletionTests {
    @Test @MainActor func deletingOneFileKeepsTheRestOfTheSeries() async throws {
        let fixture = try LocalDeletionFixture()
        defer { fixture.cleanup() }
        let first = try await fixture.importFile(name: "one.cbz", series: "Series", volume: "1")
        let second = try await fixture.importFile(name: "two.cbz", series: "SERIES", volume: "2")
        let mangaID = LocalImportRegistrar.mangaID(for: first)
        try await fixture.deletion.deleteImportedFile(itemId: first.itemId)
        let item = try #require(fixture.library.item(for: mangaID))
        #expect(item.title == "SERIES")
        #expect(item.coverURL == (await fixture.local.coverURL(itemId: second.itemId)))
        #expect(item.chapterNumbers == ["2"])
        #expect(await fixture.local.record(itemId: first.itemId) == nil)
        #expect(await fixture.local.record(itemId: second.itemId) != nil)
        #expect(fixture.works.workId(for: ListingKey(sourceId: "local", mangaId: mangaID)) != nil)
    }

    @Test @MainActor func deletingTheLastFileRemovesTheTitle() async throws {
        let fixture = try LocalDeletionFixture()
        defer { fixture.cleanup() }
        let record = try await fixture.importFile(name: "one.cbz", series: "Series", volume: "1")
        let mangaID = LocalImportRegistrar.mangaID(for: record)
        try await fixture.deletion.deleteImportedFile(itemId: record.itemId)
        #expect(!fixture.library.contains(mangaID))
        #expect(fixture.works.workId(for: ListingKey(sourceId: "local", mangaId: mangaID)) == nil)
        #expect(await fixture.local.allRecords().isEmpty)
    }

    @Test @MainActor func deletingOneFileKeepsHistory() async throws {
        let fixture = try LocalDeletionFixture()
        defer { fixture.cleanup() }
        let record = try await fixture.importFile(name: "one.cbz", series: "Series", volume: "1")
        _ = try await fixture.importFile(name: "two.cbz", series: "Series", volume: "2")
        let mangaID = LocalImportRegistrar.mangaID(for: record)
        let manga = Manga(id: mangaID, sourceId: "local", title: "Series", description: "",
                          status: "completed", year: nil, coverURL: nil, malId: nil)
        let chapter = Chapter(id: "\(record.itemId)/1", number: "1", title: "Volume 1")
        fixture.history.record(manga: manga, chapter: chapter, position: ReadingPosition(page: 0, fraction: 0), pageCount: 1)
        fixture.history.flush()
        let before = fixture.history.entry(forChapter: chapter.id)
        try await fixture.deletion.deleteImportedFile(itemId: record.itemId)
        #expect(fixture.history.entry(forChapter: chapter.id) == before)
        let reloaded = HistoryStore(defaults: fixture.suite.defaults, works: fixture.works)
        #expect(reloaded.entry(forChapter: chapter.id) == before)
        let restored = try await fixture.importFile(name: "one.cbz", series: "Series", volume: "1")
        #expect(restored.itemId == record.itemId)
        #expect(fixture.history.entry(forChapter: chapter.id) == before)
    }

    @Test @MainActor func deletingSeriesDuringImportRegistersOnlyTheNewFile() async throws {
        let fixture = try LocalDeletionFixture()
        defer { fixture.cleanup() }
        let first = try await fixture.importFile(name: "one.cbz", series: "Series", volume: "1")
        let source = fixture.root.appendingPathComponent("two.cbz")
        let xml = "<ComicInfo><Series>Series</Series><Volume>2</Volume></ComicInfo>"
        try LocalTestZip.write([("002.png", LocalTestZip.png), ("ComicInfo.xml", Data(xml.utf8))], to: source)
        let pause = ImportPagePause()
        let local = LocalLibraryStore(root: fixture.root.appendingPathComponent("library"), pageYield: { await pause.pause() })
        let task = Task { try await local.importArchive(at: source) }
        for _ in 0..<500 {
            if await pause.reached { break }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        #expect(await pause.reached)
        let mangaID = LocalImportRegistrar.mangaID(for: first)
        try await LocalLibraryDeletion(local: local, library: fixture.library, works: fixture.works).delete(itemId: mangaID)
        #expect(!fixture.library.contains(mangaID))
        await pause.release()
        guard case .imported(let record) = try await task.value else { Issue.record("Expected new import"); return }
        await fixture.registrar.register(record, in: local)
        #expect(fixture.library.item(for: mangaID)?.chapterNumbers == ["2"])
        #expect(await local.record(itemId: first.itemId) == nil)
    }

    @Test @MainActor func deletedRecordIsNotRegistered() async throws {
        let fixture = try LocalDeletionFixture()
        defer { fixture.cleanup() }
        let record = try await fixture.importFile(name: "one.cbz", series: "Series", volume: "1")
        try await fixture.deletion.deleteImportedFile(itemId: record.itemId)
        await fixture.registrar.register(record, in: fixture.local)
        #expect(fixture.library.items.isEmpty)
        #expect(fixture.works.workId(for: ListingKey(sourceId: "local", mangaId: LocalImportRegistrar.mangaID(for: record))) == nil)
    }

    @Test @MainActor func deletedMemberCannotRegisterAnUnbookmarkedSeries() async throws {
        let fixture = try LocalDeletionFixture()
        defer { fixture.cleanup() }
        let first = try await fixture.importFile(name: "one.cbz", series: "Series", volume: "1")
        _ = try await fixture.importFile(name: "two.cbz", series: "Series", volume: "2")
        try await fixture.deletion.deleteImportedFile(itemId: first.itemId)
        let mangaID = LocalImportRegistrar.mangaID(for: first)
        let manga = Manga(id: mangaID, sourceId: "local", title: "Series", description: "",
                          status: "completed", year: nil, coverURL: nil, malId: nil)
        fixture.library.toggle(manga)
        await fixture.registrar.register(first, in: fixture.local)
        #expect(!fixture.library.contains(mangaID))
    }

    @Test @MainActor func librarySeparatesLegacyListingFromInstalledSource() throws {
        let suite = TestDefaults("LibraryStoreListingKeyTests")
        defer { suite.remove() }
        let legacy = LibraryItem(id: "X", title: "Legacy", coverURL: nil, sourceId: nil)
        suite.defaults.set(try JSONEncoder().encode([legacy]), forKey: "library.items")
        let library = LibraryStore(defaults: suite.defaults)
        let installed = Manga(id: "X", sourceId: "repo:mangadex", title: "Installed",
                              description: "", status: "ongoing", year: nil, coverURL: nil, malId: nil)

        #expect(library.contains(installed) == false)
        #expect(library.item(for: ListingKey(installed)) == nil)
        library.toggle(installed)

        #expect(library.items.count == 2)
        #expect(library.items.contains { $0.id == "X" && $0.sourceId == nil })
        #expect(library.items.contains { $0.id == "X" && $0.sourceId == "repo:mangadex" })
    }

    @Test @MainActor func togglingLegacyListingRemovesOnlyLegacyItem() throws {
        let suite = TestDefaults("LibraryStoreListingKeyTests")
        defer { suite.remove() }
        let legacy = LibraryItem(id: "X", title: "Legacy", coverURL: nil, sourceId: nil)
        suite.defaults.set(try JSONEncoder().encode([legacy]), forKey: "library.items")
        let library = LibraryStore(defaults: suite.defaults)
        let installed = Manga(id: "X", sourceId: "repo:mangadex", title: "Installed",
                              description: "", status: "ongoing", year: nil, coverURL: nil, malId: nil)
        library.toggle(installed)
        let legacyListing = installed.relisted(as: ListingKey(sourceId: LegacySourceID.unattributed, mangaId: "X"))

        library.toggle(legacyListing)

        #expect(library.items.count == 1)
        #expect(library.item(for: ListingKey(installed)) != nil)
        #expect(library.item(for: ListingKey(legacyListing)) == nil)
    }

    @Test @MainActor func collectionChangesDoNotTouchAnotherListing() throws {
        let suite = TestDefaults("LibraryStoreListingKeyTests")
        defer { suite.remove() }
        let legacy = LibraryItem(id: "X", title: "Legacy", coverURL: nil, sourceId: nil,
                                 collectionIds: [LibraryCollection.readingID])
        suite.defaults.set(try JSONEncoder().encode([legacy]), forKey: "library.items")
        let library = LibraryStore(defaults: suite.defaults)
        let installed = Manga(id: "X", sourceId: "repo:mangadex", title: "Installed",
                              description: "", status: "ongoing", year: nil, coverURL: nil, malId: nil)
        let collection = "custom"

        library.toggleCollection(for: installed, collectionId: collection)
        #expect(library.item(for: ListingKey(installed))?.collectionIds == [collection])
        let legacyKey = ListingKey(sourceId: LegacySourceID.unattributed, mangaId: "X")
        #expect(library.item(for: legacyKey)?.collectionIds == [LibraryCollection.readingID])

        library.setCollections(for: installed, collectionIds: ["other"])
        #expect(library.item(for: ListingKey(installed))?.collectionIds == ["other"])
        #expect(library.item(for: legacyKey)?.collectionIds == [LibraryCollection.readingID])
    }
    @Test @MainActor func removeListingDeletesLastWork() async {
        let directory = TestDirectory("LocalLibraryDeletionTests").url
        defer { try? FileManager.default.removeItem(at: directory) }
        let works = WorkStore(directory: directory)
        let manga = Manga(id: "item", sourceId: "local", title: "Item", description: "",
                          status: "completed", year: nil, coverURL: nil, malId: nil)
        let id = works.mint(from: manga)
        works.removeListing(ListingKey(manga))
        #expect(works.work(id) == nil)
        works.flush()
        #expect(WorkStore(directory: directory).work(id) == nil)
    }

    @Test @MainActor func reimportReattachesHistoryAfterDeletion() async throws {
        let root = TestDirectory("LocalLibraryDeletionTests").url
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let archive = root.appendingPathComponent("book.cbz")
        try LocalTestZip.write([("001.png", LocalTestZip.png)], to: archive)
        let localStore = LocalLibraryStore(root: root.appendingPathComponent("library"))
        guard case .imported(let record) = try await localStore.importArchive(at: archive) else {
            Issue.record("import failed")
            return
        }
        let suite = TestDefaults("LocalLibraryDeletionTests")
        defer { suite.remove() }
        let defaults = suite.defaults
        let works = WorkStore(directory: root.appendingPathComponent("works"))
        let library = LibraryStore(defaults: defaults, works: works)
        let manga = Manga(id: record.itemId, sourceId: "local", title: record.title, description: "",
                          status: "completed", year: nil, coverURL: await localStore.coverURL(itemId: record.itemId), malId: nil)
        library.toggle(manga)
        let history = HistoryStore(defaults: defaults, works: works)
        let chapter = Chapter(id: "\(record.itemId)/1", number: "1", title: record.chapters[0].title)
        history.record(manga: manga, chapter: chapter, position: ReadingPosition(page: 0, fraction: 0), pageCount: 1)
        let deletion = LocalLibraryDeletion(local: localStore, library: library, works: works)
        try await deletion.delete(itemId: record.itemId)
        #expect(history.entry(forChapter: chapter.id) != nil)
        guard case .imported(let reimported) = try await localStore.importArchive(at: archive) else {
            Issue.record("reimport failed")
            return
        }
        #expect(reimported.itemId == record.itemId)
        #expect(history.entry(forChapter: "\(reimported.itemId)/1") != nil)
    }

    @Test @MainActor func missingStagedDirectoryStillRemovesCatalogAndWork() async throws {
        let root = TestDirectory("LocalLibraryDeletionTests").url
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let archive = root.appendingPathComponent("book.cbz")
        try LocalTestZip.write([("001.png", LocalTestZip.png)], to: archive)
        let localStore = LocalLibraryStore(root: root.appendingPathComponent("library"))
        guard case .imported(let record) = try await localStore.importArchive(at: archive) else {
            Issue.record("import failed")
            return
        }
        let suite = TestDefaults("LocalLibraryDeletionTests")
        defer { suite.remove() }
        let defaults = suite.defaults
        let works = WorkStore(directory: root.appendingPathComponent("works"))
        let library = LibraryStore(defaults: defaults, works: works)
        let manga = Manga(id: record.itemId, sourceId: "local", title: record.title, description: "",
                          status: "completed", year: nil, coverURL: nil, malId: nil)
        library.toggle(manga)
        try FileManager.default.removeItem(at: root.appendingPathComponent("library").appendingPathComponent(record.itemId))

        try await LocalLibraryDeletion(local: localStore, library: library, works: works)
            .delete(itemId: record.itemId)

        #expect(!library.contains(record.itemId))
        #expect(works.workId(for: ListingKey(manga)) == nil)
    }
}

@MainActor
private struct LocalDeletionFixture {
    let root: URL
    let suite: TestDefaults
    let local: LocalLibraryStore
    let library: LibraryStore
    let works: WorkStore
    let history: HistoryStore
    var registrar: LocalImportRegistrar { LocalImportRegistrar(library: library, works: works, readingModes: nil) }
    var deletion: LocalLibraryDeletion { LocalLibraryDeletion(local: local, library: library, works: works) }

    init() throws {
        root = TestDirectory("LocalDeletionFixture").url
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        suite = TestDefaults("LocalDeletionFixture")
        local = LocalLibraryStore(root: root.appendingPathComponent("library"))
        works = WorkStore(directory: root.appendingPathComponent("works"))
        library = LibraryStore(defaults: suite.defaults, works: works)
        history = HistoryStore(defaults: suite.defaults, works: works)
    }

    func importFile(name: String, series: String, volume: String) async throws -> LocalItemRecord {
        let source = root.appendingPathComponent(name)
        let xml = "<ComicInfo><Series>\(series)</Series><Volume>\(volume)</Volume></ComicInfo>"
        try LocalTestZip.write([("001.png", LocalTestZip.png), ("ComicInfo.xml", Data(xml.utf8))], to: source)
        guard case .imported(let record) = try await local.importArchive(at: source) else {
            throw CocoaError(.fileReadUnknown)
        }
        await registrar.register(record, in: local)
        return record
    }

    func cleanup() {
        suite.remove()
        try? FileManager.default.removeItem(at: root)
    }
}
