import XCTest
@testable import Etoki

final class ReaderControlsTests: XCTestCase {
    private let range = -2..<12

    private func turn(_ fraction: Double?, _ mode: ReadingMode, enabled: Bool = true, at current: Int = 5) -> Int? {
        ReaderControls.turn(fraction: fraction, mode: mode, enabled: enabled, current: current, stops: Array(range))
    }

    func testLettingGoOfSidewaysTurnsBackOnlyWhenThePhoneIsNotSideways() {
        XCTAssertEqual(ReaderRotation.returning(from: .sideways, device: .portrait), .portrait)
        XCTAssertEqual(ReaderRotation.returning(from: .sideways, device: .faceUp), .portrait)
        XCTAssertNil(ReaderRotation.returning(from: .sideways, device: .landscapeLeft))
        XCTAssertNil(ReaderRotation.returning(from: .upright, device: .portrait))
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

    private func showing(_ mode: ReadingMode, isPair: Bool = false, isPDF: Bool = false) -> ReaderShowing {
        ReaderShowing(mode: mode, isPair: isPair, isPDF: isPDF)
    }

    func testASettingSaysWhenItDoesNothingHere() {
        let pair = ReaderSettingNote.twoPages(nil)
        XCTAssertEqual(ReaderSettingNote.twoPages(showing(.rightToLeft, isPDF: true)), pair)
        XCTAssertEqual(ReaderSettingNote.twoPages(showing(.vertical)), "No effect in Webtoon mode. " + pair)
        let taps = ReaderSettingNote.sideTaps(nil), crop = ReaderSettingNote.cropBorders(nil)
        for mode in [ReadingMode.leftToRight, .rightToLeft] {
            XCTAssertEqual(ReaderSettingNote.sideTaps(showing(mode, isPair: true, isPDF: true)), taps)
            XCTAssertEqual(ReaderSettingNote.cropBorders(showing(mode)), crop)
            XCTAssertEqual(ReaderSettingNote.cropBorders(showing(mode, isPair: true)), "No effect on two pages side by side. " + crop)
            XCTAssertEqual(ReaderSettingNote.cropBorders(showing(mode, isPDF: true)), "No effect on this PDF. " + crop)
        }
        XCTAssertEqual(ReaderSettingNote.sideTaps(showing(.vertical)), "No effect in Webtoon mode. " + taps)
        XCTAssertEqual(ReaderSettingNote.cropBorders(showing(.vertical, isPDF: true)), "No effect in Webtoon mode. " + crop)
    }
}
