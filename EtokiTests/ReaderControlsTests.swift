import XCTest
@testable import Etoki

final class ReaderControlsTests: XCTestCase {
    private let range = -2..<12

    private func turn(_ fraction: Double?, _ mode: ReadingMode, enabled: Bool = true, at current: Int = 5) -> Int? {
        ReaderControls.turn(fraction: fraction, mode: mode, enabled: enabled, current: current, stops: Array(range))
    }

    func testTheRightSideGoesForwardLeftToRightAndBackRightToLeft() {
        XCTAssertEqual(turn(0.9, .leftToRight), 6)
        XCTAssertEqual(turn(0.1, .leftToRight), 4)
        XCTAssertEqual(turn(0.9, .rightToLeft), 4)
        XCTAssertEqual(turn(0.1, .rightToLeft), 6)
    }

    func testTheMiddleNeverTurnsThePage() {
        for fraction in [0.25, 0.5, 0.75] {
            XCTAssertNil(turn(fraction, .leftToRight))
            XCTAssertNil(turn(fraction, .rightToLeft))
        }
    }

    func testTapsShowTheControlsWhenOffZoomedOrVertical() {
        XCTAssertNil(turn(0.9, .leftToRight, enabled: false))
        XCTAssertNil(turn(nil, .leftToRight))
        XCTAssertNil(turn(0.9, .vertical))
    }

    func testATapStopsAtEitherEnd() {
        XCTAssertNil(turn(0.9, .leftToRight, at: 11))
        XCTAssertNil(turn(0.1, .leftToRight, at: -2))
        XCTAssertEqual(turn(0.9, .leftToRight, at: 10), 11)
    }

    func testTheSliderStaysOnARealPageBesideTheChapterCards() {
        XCTAssertEqual(ReaderControls.sliderPage(current: -2, pageCount: 6), 0)
        XCTAssertEqual(ReaderControls.sliderPage(current: 3, pageCount: 6), 3)
        XCTAssertEqual(ReaderControls.sliderPage(current: 7, pageCount: 6), 5)
        XCTAssertEqual(ReaderControls.sliderPage(current: 0, pageCount: 0), 0)
    }
}
