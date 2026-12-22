import XCTest
@testable import Etoki

final class WidgetReaderTests: XCTestCase {
    func testFileFailuresAndCoverNames() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let reader = WidgetSnapshotReader(directory: directory)
        XCTAssertNil(reader.read())
        let file = directory.appendingPathComponent("snapshot.json")
        try Data("bad".utf8).write(to: file)
        XCTAssertNil(reader.read())
        let snapshot = WidgetSnapshot(version: 2, generatedAt: .now, continueReading: [], newChapters: [], newChaptersTotal: 0)
        try JSONEncoder().encode(snapshot).write(to: file)
        XCTAssertNil(reader.read())
        for name in ["../secret", "/secret", "a/b.jpg", ".", "..", "", "https://example.com/a"] {
            XCTAssertNil(reader.coverURL(name))
        }
        XCTAssertEqual(reader.coverURL("cover.jpg"), directory.appendingPathComponent("covers/cover.jpg"))
        let valid = WidgetSnapshot(version: 1, generatedAt: .now, continueReading: [], newChapters: [], newChaptersTotal: 0)
        try JSONEncoder().encode(valid).write(to: file)
        XCTAssertEqual(reader.read(), valid)
        XCTAssertNil(WidgetSnapshotReader(directory: nil).read())
        XCTAssertFalse(FileManager.default.fileExists(atPath: reader.coverURL("missing.jpg")!.path))
    }
}
