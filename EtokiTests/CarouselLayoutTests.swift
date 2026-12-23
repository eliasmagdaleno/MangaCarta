import CoreGraphics
import Testing
@testable import Etoki

@Suite("For you carousel layout")
struct CarouselLayoutTests {
    @Test("The center cover faces forward at full size")
    func centerIsFlat() {
        #expect(CarouselLayout.placement(distance: 0, coverWidth: 100) == .init(x: 0, angle: 0, scale: 1))
    }

    @Test("Neighbors mirror each other: out to their side, turned, a little smaller")
    func neighborsMirror() {
        let left = CarouselLayout.placement(distance: -1, coverWidth: 100)
        let right = CarouselLayout.placement(distance: 1, coverWidth: 100)
        #expect(left.x == -right.x)
        #expect(left.angle == -right.angle)
        #expect(left.scale == right.scale)
        #expect(right.x > 50 && right.x < 100)
        #expect(left.angle > 0)
        #expect(right.scale < 1)
    }

    @Test("Covers further out keep the same turn and size, and keep moving outward")
    func furtherOutOnlyMoves() {
        let near = CarouselLayout.placement(distance: 1, coverWidth: 100)
        let far = CarouselLayout.placement(distance: 2, coverWidth: 100)
        #expect(far.angle == near.angle)
        #expect(far.scale == near.scale)
        #expect(far.x > near.x)
    }

    @Test("Nothing jumps during a drag", arguments: [-1.0, 0, 1])
    func continuous(at distance: Double) {
        let before = CarouselLayout.placement(distance: distance - 0.001, coverWidth: 100)
        let after = CarouselLayout.placement(distance: distance + 0.001, coverWidth: 100)
        #expect(abs(before.x - after.x) < 0.5)
        #expect(abs(before.angle - after.angle) < 0.5)
        #expect(abs(before.scale - after.scale) < 0.01)
    }

    @Test("The best pick opens in the middle with the next ones beside it")
    func fansOut() {
        #expect(CarouselLayout.fannedOut([0, 1, 2, 3, 4]) == [3, 1, 0, 2, 4])
        #expect(CarouselLayout.fannedOut([0, 1]) == [1, 0])
        #expect(CarouselLayout.fannedOut([0]) == [0])
        #expect(CarouselLayout.fannedOut([Int]()).isEmpty)
    }

    @Test("Dismissing a title leaves the others where they were")
    func dismissalKeepsPlaces() {
        #expect(CarouselLayout.order(previous: [3, 1, 0, 2, 4], ranked: [0, 2, 3, 4]) == [3, 0, 2, 4])
    }

    @Test("A new title fans the row out again")
    func newTitlesStartOver() {
        #expect(CarouselLayout.order(previous: [3, 1, 0, 2, 4], ranked: [9, 0, 1]) == [0, 9, 1])
        #expect(CarouselLayout.order(previous: [1, 0], ranked: []).isEmpty)
    }

    @Test("The centered title stays centered while it is still there")
    func centerStays() {
        #expect(CarouselLayout.center(previous: [1, 0, 2], current: 2, order: [0, 2], ranked: [0, 2]) == 2)
    }

    @Test("The title that takes a dismissed one's place is centered, at the end too")
    func centerMovesToNeighbor() {
        #expect(CarouselLayout.center(previous: [1, 0, 2], current: 0, order: [1, 2], ranked: [1, 2]) == 2)
        #expect(CarouselLayout.center(previous: [1, 0, 2], current: 2, order: [1, 0], ranked: [0, 1]) == 0)
    }

    @Test("After new recommendations arrive the best pick is centered")
    func centerRestarts() {
        #expect(CarouselLayout.center(previous: [1, 0, 2], current: 0, order: [7, 8, 9], ranked: [8, 9, 7]) == 8)
        #expect(CarouselLayout.center(previous: [1, 0], current: 0, order: [], ranked: []) == nil)
    }
}
