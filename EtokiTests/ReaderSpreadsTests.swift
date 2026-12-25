import Testing
@testable import Etoki

struct ReaderSpreadsTests {
    private func shown(_ count: Int, paired: Bool = true, firstAlone: Bool = true, wide: Set<Int> = []) -> [[Int]] {
        ReaderSpreads(pageCount: count, paired: paired, firstAlone: firstAlone, wide: wide).groups.map(Array.init)
    }

    @Test func pagesPairAfterACover() {
        #expect(shown(6) == [[0], [1, 2], [3, 4], [5]])
        #expect(shown(5) == [[0], [1, 2], [3, 4]])
        #expect(shown(4, firstAlone: false) == [[0, 1], [2, 3]])
    }

    @Test func unpairedIsOnePageEach() {
        #expect(shown(3, paired: false) == [[0], [1], [2]])
    }

    @Test func aWidePageStandsAloneAndPairingStartsAgainAfterIt() {
        #expect(shown(7, wide: [2]) == [[0], [1], [2], [3, 4], [5, 6]])
        #expect(shown(4, wide: [0]) == [[0], [1, 2], [3]])
    }

    @Test(arguments: 0..<9, [Set<Int>(), [1], [2, 3]])
    func everyPageAppearsExactlyOnce(count: Int, wide: Set<Int>) {
        #expect(shown(count, firstAlone: false, wide: wide).flatMap { $0 } == Array(0..<count))
    }

    @Test func aPageOrCardFindsItsGroup() {
        let spreads = ReaderSpreads(pageCount: 6, paired: true, firstAlone: true)
        #expect(spreads.group(of: 4) == 3..<5)
        #expect(spreads.group(of: -1) == -1..<0)
        #expect(spreads.group(of: 6) == 6..<7)
    }

    @Test func turningSkipsTheSecondPageOfAPairAndReachesTheCards() {
        let stops = [-2, -1, 0, 1, 3, 5, 6, 7]
        #expect(ReaderControls.step(forward: true, current: 1, stops: stops) == 3)
        // On the second page of a pair, after turning the device.
        #expect(ReaderControls.step(forward: true, current: 4, stops: stops) == 5)
        #expect(ReaderControls.step(forward: false, current: 4, stops: stops) == 1)
        #expect(ReaderControls.step(forward: true, current: 5, stops: stops) == 6)
        #expect(ReaderControls.step(forward: true, current: 7, stops: stops) == nil)
        #expect(ReaderControls.step(forward: false, current: -2, stops: stops) == nil)
    }

    @Test func aPairIsSpokenAsTwoPages() {
        #expect(ReaderAccessibility.pageIndicatorLabel(pages: 1..<3, pageCount: 6) == "Pages 2 and 3 of 6")
        #expect(ReaderAccessibility.pageIndicatorLabel(pages: 0..<1, pageCount: 6) == "Page 1 of 6")
    }
}
