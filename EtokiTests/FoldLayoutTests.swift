import XCTest
@testable import Etoki

/// Sizes and regions are the ones iOS 27.3 reports for iPhone Duo.
final class FoldLayoutTests: XCTestCase {
    private let outer = CGSize(width: 466, height: 678)
    private let inner = CGSize(width: 951, height: 669)
    private let camera = CGRect(x: 399.7, y: 29.3, width: 37, height: 37)
    /// The clock's corner, with the reader's controls showing and hidden.
    private let clock = CGRect(x: 382, y: 0, width: 84, height: 174)
    private let clockHidden = CGRect(x: 382, y: 0, width: 84, height: 82)

    private func page(_ aspect: CGFloat, in area: CGRect) -> CGRect {
        let width = min(area.width, area.height * aspect)
        return CGRect(x: area.midX - width / 2, y: area.midY - width / aspect / 2, width: width, height: width / aspect)
    }

    func testAPageMovesClearOfTheCamera() {
        let area = FoldLayout.pageArea(in: outer, aspect: 2 / 3, covered: [camera])
        XCTAssertFalse(page(2 / 3, in: area).intersects(camera))
        XCTAssertEqual(area.minX, 0, "giving up the top leaves a larger page than giving up the side")
        XCTAssertEqual(area.width, outer.width)
    }

    func testShowingTheControlsDoesNotMoveThePage() {
        XCTAssertEqual(FoldLayout.pageArea(in: outer, aspect: 2 / 3, covered: [camera, clock]),
                       FoldLayout.pageArea(in: outer, aspect: 2 / 3, covered: [camera, clockHidden]))
    }

    /// Anything else would pull a pair off the fold.
    func testTheClockAloneTakesNothing() {
        let clock = CGRect(x: 909, y: 0, width: 84, height: 124)
        XCTAssertEqual(FoldLayout.pageArea(in: inner, aspect: 4 / 3, covered: [clock]), CGRect(origin: .zero, size: inner))
    }

    func testAPageThatMissesTheCameraKeepsTheWholeScreen() {
        XCTAssertEqual(FoldLayout.pageArea(in: outer, aspect: 1.5, covered: [camera]), CGRect(origin: .zero, size: outer))
    }

    func testAnUndrawnPageKeepsTheWholeScreen() {
        XCTAssertEqual(FoldLayout.pageArea(in: outer, aspect: 0, covered: [camera]), CGRect(origin: .zero, size: outer))
    }

    func testClosingAndOpeningAreToldApart() {
        XCTAssertEqual(FoldLayout.posture(in: inner, regions: DisplayRegions(hasFold: true)), .open)
        XCTAssertEqual(FoldLayout.posture(in: outer, regions: DisplayRegions(covered: [camera, clock])), .closed)
    }

    /// Sharing the open screen with another app also hides the fold; that is not a closed phone.
    func testNeitherScreenIsGuessedAt() {
        let beside = CGSize(width: 470, height: 669)
        XCTAssertNil(FoldLayout.posture(in: beside, regions: DisplayRegions(covered: [CGRect(x: 428, y: 0, width: 84, height: 124)])))
        XCTAssertNil(FoldLayout.posture(in: inner, regions: DisplayRegions()), "iOS says this while changing screens")
    }

    func testAVerticalChapterIsNarrowerOnlyOnAnOpenFoldHeldSideways() {
        XCTAssertEqual(FoldLayout.stripWidth(in: inner, hasFold: true), 502)
        XCTAssertNil(FoldLayout.stripWidth(in: inner, hasFold: false), "an iPad or a phone on its side")
        XCTAssertNil(FoldLayout.stripWidth(in: CGSize(width: 669, height: 951), hasFold: true), "open and upright")
    }
}

/// Opening, closing or turning a device changes the strips' width, and the scroll view keeps its
/// offset in points: the same offset is then another place in the chapter.
final class StripResizeTests: XCTestCase {
    private func frames(width: CGFloat, page: Int, top: CGFloat) -> [Int: StripFrame] {
        [page: StripFrame(rect: CGRect(x: 0, y: top, width: width, height: width * 2), isDecoded: true)]
    }

    private func reading(_ page: Int) -> StripMetrics {
        let metrics = StripMetrics()
        metrics.viewport = CGRect(x: 0, y: 0, width: 951, height: 669)
        metrics.positionedRequest = 1
        XCTAssertFalse(metrics.replaceFrames(frames(width: 502, page: page, top: -251)))
        XCTAssertTrue(metrics.capture(completedRequest: 1))
        return metrics
    }

    func testAResizeKeepsThePlaceFromBeforeIt() {
        let metrics = reading(3)
        XCTAssertTrue(metrics.replaceFrames(frames(width: 466, page: 7, top: -10)))
        XCTAssertEqual(metrics.resizeTarget, ReadingPosition(page: 3, fraction: 0.25))
        XCTAssertFalse(metrics.capture(completedRequest: 1), "page 8 was never read")
        XCTAssertEqual(metrics.live?.page, 3)
    }

    func testASecondResizeBeforeTheFirstSettlesKeepsTheSamePlace() {
        let metrics = reading(3)
        _ = metrics.replaceFrames(frames(width: 951, page: 1, top: -10))
        XCTAssertTrue(metrics.replaceFrames(frames(width: 466, page: 7, top: -10)))
        XCTAssertEqual(metrics.resizeTarget?.page, 3)
    }

    func testScrollingIsNotAResize() {
        let metrics = reading(3)
        XCTAssertFalse(metrics.replaceFrames(frames(width: 502, page: 4, top: -10)))
        XCTAssertNil(metrics.resizeTarget)
    }

    /// Restoring is already on its way to the right place.
    func testAResizeBeforeTheReaderIsPlacedIsIgnored() {
        let metrics = StripMetrics()
        _ = metrics.replaceFrames(frames(width: 502, page: 0, top: 0))
        XCTAssertFalse(metrics.replaceFrames(frames(width: 466, page: 0, top: 0)))
    }

    func testANewChapterForgetsTheOldPlace() {
        let metrics = reading(3)
        _ = metrics.replaceFrames(frames(width: 466, page: 7, top: -10))
        metrics.resetForNewChapter()
        XCTAssertNil(metrics.resizeTarget)
    }
}
