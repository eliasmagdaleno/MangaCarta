import XCTest
@testable import Etoki

final class WidgetRowPresentationTests: XCTestCase {
    func testWidgetCopy() {
        XCTAssertEqual(WidgetKind.reading.title, "Continue Reading")
        XCTAssertEqual(WidgetKind.updates.title, "New Chapters")
        XCTAssertEqual(WidgetKind.reading.empty, "Nothing in progress — open a saved title to see it here")
        XCTAssertEqual(WidgetKind.updates.empty, "No new chapters yet")
        XCTAssertEqual(WidgetKind.reading.description, "Continue reading your saved titles.")
        XCTAssertEqual(WidgetKind.updates.description, "New chapters from your saved titles.")
        XCTAssertEqual(WidgetRowPresentation.hint, "Opens in Etoki")
    }
    func testEveryProgressShapeAndSingularCounts() {
        func presentation(_ progress: WidgetWorkRow.Progress?, count: Int = 1,
                          kind: WidgetKind = .reading) -> WidgetRowPresentation {
            WidgetRowPresentation(row: WidgetWorkRow(workId: UUID(), title: "Fixture", isRedacted: false,
                progress: progress, newChapterCount: count, date: .now, coverFile: nil), kind: kind)
        }
        let unknown = presentation(.inChapter(chapter: "2.5", page: 1, pageCount: 0))
        XCTAssertEqual(unknown.metadata, "Ch. 2.5")
        XCTAssertEqual(unknown.label, "Fixture, chapter 2.5")
        let finished = presentation(.finishedChapter(chapter: "12", unread: 3))
        XCTAssertEqual(finished.metadata, "Ch. 12 read · 3 unread")
        XCTAssertEqual(finished.label, "Fixture, chapter 12 read, 3 unread")
        XCTAssertEqual(presentation(.finishedChapter(chapter: "12", unread: 0)).label,
                       "Fixture, chapter 12 read, caught up")
        XCTAssertEqual(presentation(nil).label, "Fixture")
        XCTAssertEqual(presentation(nil, kind: .updates).label, "Fixture, 1 new chapter")
    }
    func testProgressAndRedaction() {
        let row = WidgetWorkRow(workId: UUID(), title: "Fixture", isRedacted: false,
            progress: .inChapter(chapter: "12", page: 8, pageCount: 20), newChapterCount: 2,
            date: .now, coverFile: nil)
        XCTAssertEqual(WidgetRowPresentation(row: row, kind: .reading).label, "Fixture, chapter 12, page 8 of 20")
        XCTAssertEqual(WidgetRowPresentation(row: row, kind: .updates).metadata, "2 new chapters")
        XCTAssertEqual(WidgetRowPresentation(row: row, kind: .updates).shortMetadata, "2 new")
        XCTAssertEqual(WidgetRowPresentation(row: row, kind: .reading).shortMetadata, "Ch. 12 · p. 8/20")
        let hidden = WidgetWorkRow(workId: row.id, title: "Secret", isRedacted: true,
            progress: row.progress, newChapterCount: 2, date: .now, coverFile: "secret.jpg")
        XCTAssertEqual(WidgetRowPresentation(row: hidden, kind: .updates).label, "A followed title has new chapters")
        XCTAssertEqual(WidgetRowPresentation(row: hidden, kind: .reading).label, "A followed title")
        XCTAssertEqual(WidgetRowPresentation(row: hidden, kind: .updates).shortMetadata, "")
        XCTAssertEqual(WidgetRowPresentation.more(total: 5), "+4 more")
        XCTAssertEqual(WidgetRowPresentation.footer(total: 1), "1 title has new chapters")
        XCTAssertEqual(WidgetRowPresentation.footer(total: 5), "5 titles have new chapters")
    }
}
