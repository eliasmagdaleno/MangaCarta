import XCTest
import UIKit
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
        let row = WidgetWorkRow(workId: UUID(), title: "Fixture", isRedacted: false, progress: nil,
                                newChapterCount: 1, date: .now, coverFile: "missing.jpg")
        XCTAssertNil(reader.coverImage(for: row))
        let covers = directory.appendingPathComponent("covers")
        try FileManager.default.createDirectory(at: covers, withIntermediateDirectories: true)
        let cover = covers.appendingPathComponent("missing.jpg")
        try Data("corrupt image".utf8).write(to: cover)
        XCTAssertNil(reader.coverImage(for: row))
        let image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 3)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 3))
        }
        try XCTUnwrap(image.jpegData(compressionQuality: 0.7)).write(to: cover)
        XCTAssertNotNil(reader.coverImage(for: row))
        let redacted = WidgetWorkRow(workId: row.id, title: "Private", isRedacted: true, progress: nil,
                                     newChapterCount: 1, date: .now, coverFile: "missing.jpg")
        XCTAssertNil(reader.coverImage(for: redacted))
    }
}
