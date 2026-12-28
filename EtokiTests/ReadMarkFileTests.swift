import Foundation
import Testing
@testable import Etoki

/// Read marks moved out of `UserDefaults` because iOS refuses to store more than about 4 MB there.
@MainActor
final class ReadMarkFileTests {
    private let suite = TestDefaults("ReadMarkFileTests")
    private let folder = TestDirectory("ReadMarkFileTests")
    deinit { suite.remove(); folder.remove() }

    private var defaults: UserDefaults { suite.defaults }
    private var file: ReadMarkFile { ReadMarkFile(directory: folder.url) }

    private let marks = [
        ReadMark(mangaId: "one", chapterId: "1a", chapterNumber: "1", sourceId: "a"),
        ReadMark(mangaId: "two", chapterId: "2a", chapterNumber: "12.5", sourceId: nil),
        ReadMark(mangaId: "one", chapterId: "1b", chapterNumber: "", sourceId: "a"),
        ReadMark(mangaId: "one", chapterId: "1a", chapterNumber: "1", sourceId: "b")
    ]
    private let manga = Manga(id: "one", sourceId: "a", title: "One", description: "", status: "", year: nil,
                              coverURL: nil, malId: nil)

    private func history() -> HistoryStore { HistoryStore(defaults: defaults, marksDirectory: folder.url) }

    @Test func everyMarkComesBack() throws {
        let decoded = try #require(ReadMarkFile.decode(try ReadMarkFile.encode(marks)))
        #expect(decoded.count == marks.count)
        #expect(Set(decoded) == Set(marks))
    }

    @Test func damagedFilesAreRefused() {
        #expect(!ReadMarkFile.canRead(Data("{}".utf8)))
        #expect(!ReadMarkFile.canRead(Data(#"[{"mangaId":"a","chapterIds":["1","2"],"numbers":["1"]}]"#.utf8)))
        #expect(ReadMarkFile.canRead(Data("[]".utf8)))
    }

    @Test func oldMarksMoveToTheFileOnce() throws {
        defaults.set(try JSONEncoder().encode(marks), forKey: "history.readMarks")
        #expect(Set(history().readMarks) == Set(marks))
        #expect(defaults.object(forKey: "history.readMarks") == nil)
        #expect(Set(try #require(file.read())) == Set(marks))
        #expect(Set(history().readMarks) == Set(marks))
    }

    @Test func marksStayPutWhenTheFileCannotBeWritten() throws {
        // A folder where the file should be: every write fails.
        try FileManager.default.createDirectory(at: file.url, withIntermediateDirectories: true)
        defaults.set(try JSONEncoder().encode(marks), forKey: "history.readMarks")
        #expect(Set(history().readMarks) == Set(marks))
        #expect(defaults.data(forKey: "history.readMarks") != nil)
        #expect(Set(history().readMarks) == Set(marks))
    }

    @Test func theFileWinsOverALeftoverSetting() throws {
        #expect(file.write([marks[0]]))
        defaults.set(try JSONEncoder().encode(marks), forKey: "history.readMarks")
        #expect(history().readMarks == [marks[0]])
        #expect(defaults.object(forKey: "history.readMarks") == nil)
    }

    @Test func turningPagesDoesNotRewriteTheMarks() throws {
        let store = history()
        store.markRead(manga: manga, chapter: Chapter(id: "c1", number: "1", title: nil))
        #expect(file.read()?.count == 1)
        try FileManager.default.removeItem(at: file.url)
        store.record(manga: manga, chapter: Chapter(id: "c2", number: "2", title: nil),
                     position: ReadingPosition(page: 0), pageCount: 5)
        store.flush()
        #expect(file.read() == nil)
        store.markRead(manga: manga, chapter: Chapter(id: "c3", number: "3", title: nil))
        #expect(file.read()?.count == 2)
    }

    @Test func markingManyChaptersSkipsThoseAlreadyMarked() {
        let store = history()
        let chapters = (1...3).map { Chapter(id: "c\($0)", number: "\($0)", title: nil) }
        store.markRead(manga: manga, chapter: chapters[1])
        store.markRead(manga: manga, chapters: chapters + chapters)
        #expect(store.readMarks.map(\.chapterId).sorted() == ["c1", "c2", "c3"])
    }

    @Test func backupsFromBeforeAndAfterTheMoveRestore() throws {
        let service = LibraryBackupService(directory: folder.url, defaults: defaults)
        // After: the file is in the backup.
        #expect(file.write(marks))
        let new = try service.read(service.encoded(service.make()))
        #expect(new.files[ReadMarkFile.name] != nil)

        // Before: marks are a setting, and restoring must not keep the newer file beside them.
        var old = new
        old.files[ReadMarkFile.name] = nil
        old.settings["history.readMarks"] = .data(try JSONEncoder().encode([marks[1]]))
        try service.stage(old)
        service.applyStaged()
        #expect(history().readMarks == [marks[1]])

        try service.stage(new)
        service.applyStaged()
        #expect(Set(history().readMarks) == Set(marks))
    }

    @Test func aBackupWithDamagedMarksIsRefused() throws {
        let service = LibraryBackupService(directory: folder.url, defaults: defaults)
        var backup = service.make()
        backup.files[ReadMarkFile.name] = Data("nonsense".utf8)
        let data = try service.encoded(backup)
        #expect(throws: LibraryBackupError.damaged) { try service.read(data) }
    }
}
