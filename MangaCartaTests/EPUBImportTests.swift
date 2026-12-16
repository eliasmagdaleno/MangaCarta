import Foundation
import Testing
import UIKit
@testable import MangaCarta

@Suite struct EPUBImportTests {
    struct Fixture {
        let directory = TestDirectory("EPUBImport")
        var root: URL { directory.url.appendingPathComponent("library") }
        func write(_ data: Data, name: String = "Book.epub") throws -> URL {
            try FileManager.default.createDirectory(at: directory.url, withIntermediateDirectories: true)
            let url = directory.url.appendingPathComponent(name)
            try data.write(to: url)
            return url
        }
        func store() -> LocalLibraryStore {
            LocalLibraryStore(root: root, availableCapacity: LocalRARImportTests.plenty)
        }
        func stagingIsEmpty() throws -> Bool {
            try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(".staging").path).isEmpty
        }
    }

    static func book(pages: [Data] = [EPUBFixture.picture()], metadata: String = "", comicInfo: String? = nil,
                     cover: Data? = nil, blankPageCount: Int = 0, direction: String = "") -> Data {
        var manifest = "", spine = "", members: [EPUBFixture.Member] = []
        for (index, page) in pages.enumerated() {
            manifest += "<item id='d\(index)' href='p\(index).xhtml' media-type='application/xhtml+xml'/>"
            manifest += "<item id='i\(index)' href='images/odd\(index).bin' media-type='image/png'/>"
            spine += "<itemref idref='d\(index)'/>"
            members.append(.init("OPS/p\(index).xhtml", EPUBFixture.xhtml("<img src='images/odd\(index).bin'/>")))
            members.append(.init("OPS/images/odd\(index).bin", data: page))
        }
        for index in 0..<blankPageCount {
            manifest += "<item id='blank\(index)' href='blank\(index).xhtml' media-type='application/xhtml+xml'/>"
            spine += "<itemref idref='blank\(index)'/>"
            members.append(.init("OPS/blank\(index).xhtml", EPUBFixture.xhtml("")))
        }
        if let cover {
            manifest += "<item id='cover' href='cover.png' media-type='image/png' properties='cover-image'/>"
            members.append(.init("OPS/cover.png", data: cover))
        }
        if let comicInfo { members.append(.init("ComicInfo.xml", comicInfo)) }
        return EPUBFixture.archive(EPUBFixture.members(opf: EPUBFixture.opf(
            manifest: manifest, spine: spine, metadata: metadata, direction: direction), extra: members.reversed()))
    }

    static func record(_ result: LocalImportResult) throws -> LocalItemRecord {
        guard case .imported(let record) = result else { throw CocoaError(.fileReadUnknown) }
        return record
    }

    @Test func importsXHTMLWrappedPagesInOPFSpineOrder() async throws {
        let f = Fixture(); defer { f.directory.remove() }
        let pages = [LocalRARImportTests.png(width: 2, height: 3, red: 0.1),
                     LocalRARImportTests.png(width: 4, height: 1, red: 0.9)]
        let store = f.store(), events = LocalRARImportTests.Box<[LocalImportProgress]>([])
        let record = try Self.record(await store.importArchive(at: f.write(Self.book(pages: pages))) {
            event in events.with { $0.append(event) }
        })
        #expect(record.format.rawValue == "epub")
        let urls = await store.pageURLs(itemId: record.itemId, chapter: 1)
        #expect(try urls.map { try Data(contentsOf: $0) } == pages)
        #expect(events.current.map { $0.format?.rawValue } == ["epub", "epub"])
        #expect(try f.stagingIsEmpty())
    }

    @Test func metadataAndCoverPrecedence() async throws {
        let f = Fixture(); defer { f.directory.remove() }
        let store = f.store()
        let metadata = "<dc:title>OPF title</dc:title><dc:creator>A</dc:creator><dc:creator>B</dc:creator><dc:description>Summary</dc:description>"
        let comic = "<ComicInfo><Title>Comic title</Title><Writer>Writer</Writer><Pages><Page Image='1' Type='FrontCover'/></Pages></ComicInfo>"
        let pages = [LocalRARImportTests.png(width: 2, height: 4, red: 0.1),
                     LocalRARImportTests.png(width: 5, height: 2, red: 0.9)]
        let record = try Self.record(await store.importArchive(at: f.write(Self.book(
            pages: pages, metadata: metadata, comicInfo: comic, cover: EPUBFixture.picture()))))
        #expect(record.title == "Comic title")
        #expect(record.comicInfo?.writer == "Writer")
        #expect(record.comicInfo?.summary == "Summary")
        let cover = try #require(await store.coverURL(itemId: record.itemId))
        #expect(UIImage(contentsOfFile: cover.path)?.size.width == UIImage(data: pages[1])?.size.width)
        let opf = try Self.record(await store.importArchive(at: f.write(Self.book(metadata: metadata,
            cover: pages[1]), name: "OPF.epub")))
        #expect(opf.title == "OPF title")
        #expect(opf.comicInfo?.writer == "A, B")
        let opfCover = try #require(await store.coverURL(itemId: opf.itemId))
        #expect(UIImage(contentsOfFile: opfCover.path)?.size.width == UIImage(data: pages[1])?.size.width)
    }

    @Test func badCoverFallsBack() async throws {
        let f = Fixture(); defer { f.directory.remove() }
        let store = f.store()
        let record = try Self.record(await store.importArchive(at: f.write(Self.book(cover: Data("bad".utf8)))))
        let cover = try #require(await store.coverURL(itemId: record.itemId))
        #expect(UIImage(contentsOfFile: cover.path) != nil)
    }

    @Test @MainActor func seriesPositionIsAVolumeNeverAChapter() async throws {
        let f = Fixture(); defer { f.directory.remove() }
        let store = f.store()
        let metadata = "<meta name='calibre:series' content='Saga'/><meta name='calibre:series_index' content='3'/>"
        let record = try Self.record(await store.importArchive(at: f.write(Self.book(metadata: metadata))))
        #expect(record.comicInfo?.volume == "3")
        #expect(record.comicInfo?.number == nil)
        #expect(record.chapters[0].title == "Vol. 3")
        #expect(!store.authoritativeChapterSnapshot.contains("\(record.itemId)/1"))
        let suite = TestDefaults("EPUBVolume"); defer { suite.remove() }
        let works = WorkStore(directory: f.directory.url.appendingPathComponent("works"))
        var completions = 0
        let history = HistoryStore(defaults: suite.defaults, works: works,
            authoritativeLocalChapter: { store.authoritativeChapterSnapshot.contains($0) },
            chapterCompleted: { _ in completions += 1 })
        let manga = Manga(id: LocalSeriesIdentity.seriesID(for: "saga"), sourceId: LocalSource.sourceID,
                          title: "Saga", description: "", status: "completed", year: nil, coverURL: nil, malId: nil)
        let chapter = try #require(try await LocalSource(store: store).chapters(mangaId: manga.id).first)
        history.record(manga: manga, chapter: chapter, position: ReadingPosition(page: 0), pageCount: 1)
        #expect(completions == 0)
    }

    @Test func epubAlreadyImportedAsZipIsADuplicate() async throws {
        let f = Fixture(); defer { f.directory.remove() }
        let store = f.store(), data = Self.book()
        let record = try Self.record(await store.importArchive(at: f.write(data, name: "Book.zip")))
        #expect(record.format.rawValue == "epub")
        #expect(try await store.importArchive(at: f.write(data)) == .duplicate(itemId: record.itemId))
    }

    @Test func pageFilesUseGeneratedNames() async throws {
        let f = Fixture(); defer { f.directory.remove() }
        let record = try Self.record(await f.store().importArchive(at: f.write(Self.book())))
        #expect(record.chapters[0].pageFiles == ["0001.png"])
    }

    @Test func undecodablePageRejectsWholeImport() async throws {
        let f = Fixture(); defer { f.directory.remove() }
        let store = f.store()
        await #expect(throws: LocalImportError.self) {
            try await store.importArchive(at: f.write(Self.book(pages: [EPUBFixture.picture(), LocalRARImportTests.undecodablePNG])))
        }
        #expect(await store.allRecords().isEmpty)
        #expect(try f.stagingIsEmpty())
    }

    @Test func directoryEPUBIsRefused() async throws {
        let f = Fixture(); defer { f.directory.remove() }
        let url = f.directory.url.appendingPathComponent("Package.epub")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let store = f.store()
        await #expect(throws: LocalImportError.self) { try await store.importArchive(at: url) }
        #expect(try f.stagingIsEmpty())
    }

    @Test func spaceIsCheckedBeforeEveryPage() async throws {
        let f = Fixture(); defer { f.directory.remove() }
        let capacity = LocalRARImportTests.Box<UInt64>(UInt64.max / 2)
        let store = LocalLibraryStore(root: f.root, availableCapacity: { _ in capacity.current },
                                      pageYield: { capacity.with { $0 = 0 } })
        await #expect(throws: LocalImportError.insufficientSpace) {
            try await store.importArchive(at: f.write(Self.book(pages: [EPUBFixture.picture(), EPUBFixture.picture()])))
        }
        #expect(await store.allRecords().isEmpty)
        #expect(try f.stagingIsEmpty())
    }

    @Test func cancelOrFailureLeavesNoItemAndNoStaging() async throws {
        let f = Fixture(); defer { f.directory.remove() }
        let store = LocalLibraryStore(root: f.root, availableCapacity: LocalRARImportTests.plenty,
                                      pageYield: { withUnsafeCurrentTask { $0?.cancel() } })
        let url = try f.write(Self.book())
        let task = Task { try await store.importArchive(at: url) }
        await #expect(throws: LocalImportError.cancelled) { try await task.value }
        #expect(await store.allRecords().isEmpty)
        #expect(try f.stagingIsEmpty())
        // The gate is released after cancellation: a new caller can use the store.
        let empty = try f.write(EPUBFixture.archive([]), name: "Empty.zip")
        await #expect(throws: LocalImportError.noImages) { try await store.importArchive(at: empty) }
    }

    @Test func bytesWinOverTheEPUBExtension() async throws {
        let f = Fixture(); defer { f.directory.remove() }
        let pdf = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 10, height: 10)).pdfData { $0.beginPage() }
        let record = try Self.record(await f.store().importArchive(at: f.write(pdf)))
        #expect(record.format == .pdf)
    }

    @Test func zipKeepsItsNonStrictBehavior() async throws {
        let f = Fixture(); defer { f.directory.remove() }
        let store = LocalLibraryStore(root: f.root, availableCapacity: { _ in 0 })
        let data = EPUBFixture.archive([.init("broken.png", data: LocalRARImportTests.undecodablePNG)])
        let record = try Self.record(await store.importArchive(at: f.write(data, name: "Loose.zip")))
        #expect(record.format == .zip)
        #expect(record.chapters[0].pageCount == 1)
    }

    @Test(arguments: [1, 2]) @MainActor func skippedPagesAreReportedOnce(skipped: Int) async throws {
        let f = Fixture(); defer { f.directory.remove() }
        let defaults = TestDefaults("EPUBNotice"); defer { defaults.remove() }
        let store = f.store(), works = WorkStore(directory: f.directory.url.appendingPathComponent("works"))
        let registry = SourceRegistry(sources: [LocalSource(store: store)], defaults: defaults.defaults)
        let library = LibraryStore(defaults: defaults.defaults, works: works, registry: registry)
        let modes = ReadingModeStore(defaults: defaults.defaults, works: works)
        var announcements: [String] = []
        let model = LocalImportViewModel(announce: { announcements.append($0) })
        model.configure(registry: registry, library: library, works: works, readingModes: modes)
        let book = Self.book(pages: Array(repeating: EPUBFixture.picture(), count: skipped), blankPageCount: skipped)
        await model.importFilesAndWait([try f.write(book)])
        #expect(model.errors.isEmpty)
        let expected = ["Book.epub: imported without 1 page that has no picture.",
                        "Book.epub: imported without 2 pages that have no picture."][skipped - 1]
        #expect(model.notices == [expected])
        #expect(announcements == model.notices)
        let record = try #require(await store.allRecords().first)
        let json = try Data(contentsOf: f.root.appendingPathComponent(record.itemId).appendingPathComponent("item.json"))
        #expect(!String(decoding: json, as: UTF8.self).contains("skippedPageCount"))
        await model.importFilesAndWait([try f.write(book)])
        #expect(model.notices.isEmpty)
    }

    @Test func oversizedPictureRefusesTheBook() async throws {
        let f = Fixture(); defer { f.directory.remove() }
        let edge = 10001, bytes = ((edge + 31) / 32) * 4 * edge
        var image = Data(repeating: 0, count: 62 + bytes)
        func put(_ value: UInt32, _ index: Int) {
            for offset in 0..<4 { image[index + offset] = UInt8(truncatingIfNeeded: value >> (offset * 8)) }
        }
        image[0] = 0x42; image[1] = 0x4d
        put(UInt32(image.count), 2); put(62, 10); put(40, 14)
        put(UInt32(edge), 18); put(UInt32(edge), 22)
        image[26] = 1; image[28] = 1
        put(UInt32(bytes), 34); put(2, 46); put(2, 50)
        image[58] = 255; image[59] = 255; image[60] = 255
        #expect(!ImageCache.withinPixelLimit(image))
        let store = f.store()
        await #expect(throws: LocalImportError.self) {
            try await store.importArchive(at: f.write(Self.book(pages: [image])))
        }
        #expect(await store.allRecords().isEmpty)
        #expect(try f.stagingIsEmpty())
    }

    @Test @MainActor func groupsWithAnExistingCBZSeriesAndKeepsItsReadState() async throws {
        let f = Fixture(); defer { f.directory.remove() }
        let suite = TestDefaults("EPUBGrouping"); defer { suite.remove() }
        let store = f.store()
        let (model, library, works) = LocalRARImportTests.importer(root: f.directory.url, store: store, suite: suite)
        let cbz = try f.write(EPUBFixture.archive([
            .init("001.png", data: EPUBFixture.picture()),
            .init("ComicInfo.xml", "<ComicInfo><Series>Saga</Series><Number>1</Number><Volume>1</Volume></ComicInfo>")]), name: "First.cbz")
        await model.importFilesAndWait([cbz])
        let mangaID = LocalSeriesIdentity.seriesID(for: "saga")
        let manga = Manga(id: mangaID, sourceId: LocalSource.sourceID, title: "Saga", description: "",
                          status: "completed", year: nil, coverURL: nil, malId: nil)
        let source = LocalSource(store: store)
        let chapter = try #require(try await source.chapters(mangaId: mangaID).first)
        let history = HistoryStore(defaults: suite.defaults, works: works)
        history.markRead(manga: manga, chapter: chapter)
        let epub = try f.write(Self.book(metadata: "<meta name='calibre:series' content='Saga'/>"
            + "<meta name='calibre:series_index' content='2'/>"))
        await model.importFilesAndWait([epub])
        #expect(model.errors.isEmpty)
        #expect(library.items.count == 1)
        #expect(try await source.chapters(mangaId: mangaID).map(\.number) == ["1", "2"])
        #expect(history.isRead(chapterId: chapter.id))
    }

    @Test @MainActor func deleteAndReimportRestoresHistory() async throws {
        let f = Fixture(); defer { f.directory.remove() }
        let suite = TestDefaults("EPUBHistory"); defer { suite.remove() }
        let store = f.store()
        let (model, library, works) = LocalRARImportTests.importer(root: f.directory.url, store: store, suite: suite)
        let url = try f.write(Self.book())
        await model.importFilesAndWait([url])
        let record = try #require(await store.allRecords().first)
        let manga = Manga(id: record.itemId, sourceId: LocalSource.sourceID, title: record.title, description: "",
                          status: "completed", year: nil, coverURL: nil, malId: nil)
        let source = LocalSource(store: store)
        let chapter = try #require(try await source.chapters(mangaId: record.itemId).first)
        let history = HistoryStore(defaults: suite.defaults, works: works)
        history.markRead(manga: manga, chapter: chapter)
        try await LocalLibraryDeletion(local: store, library: library, works: works).delete(itemId: record.itemId)
        await model.importFilesAndWait([url])
        let restored = try #require(try await source.chapters(mangaId: record.itemId).first)
        #expect(restored.id == chapter.id)
        #expect(history.isRead(chapterId: restored.id))
    }

    @Test func symlinkEntryIsNotAPage() async throws {
        let f = Fixture(); defer { f.directory.remove() }
        var data = Self.book(pages: [Data("../../outside.png".utf8)])
        // Mark the picture's central directory entry as a Unix symlink. Its payload is a path,
        // never a file to follow or a page to copy.
        let marker = Data([0x50, 0x4b, 0x01, 0x02])
        var offset = 0
        while let range = data.range(of: marker, in: offset..<data.count) {
            let start = range.lowerBound
            if data[(start + 46)...].starts(with: Data("OPS/images/odd0.bin".utf8)) {
                data[start + 5] = 3
                data[start + 40] = 0xff; data[start + 41] = 0xa1
                break
            }
            offset = start + 4
        }
        let store = f.store()
        await #expect(throws: LocalImportError.self) { try await store.importArchive(at: f.write(data)) }
        #expect(await store.allRecords().isEmpty)
        #expect(try f.stagingIsEmpty())
    }
}
