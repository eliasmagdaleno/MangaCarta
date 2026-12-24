import Foundation
import QuartzCore
import Testing
@testable import Etoki

@Suite("Rotating cover: turning")
struct CoverTurnTests {
    private let start = Date(timeIntervalSinceReferenceDate: 1_000)
    private func after(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    private func held(at angle: Double) -> CoverTurn {
        var turn = CoverTurn()
        turn.hold(angle)
        return turn
    }

    @Test("It starts facing forward and at rest")
    func startsForward() {
        let turn = CoverTurn()
        #expect(turn.angle(at: start) == 0)
        #expect(turn.facing == .front)
        #expect(!turn.isSettling)
    }

    @Test("Released near the front or back, it squares up; elsewhere it stays", arguments: [
        (30.0, 0.0), (-39, 0), (145, 180), (215, 180), (-150, -180), (350, 360), (90, 90), (-100, -100),
    ])
    func rests(released: Double, expected: Double) {
        var turn = held(at: released)
        turn.release(velocity: 0, at: start, animated: true)
        #expect(turn.angle(at: after(CoverTurn.settleDuration)) == expected)
    }

    @Test("A settle starts where the finger left it and never swings past")
    func settlesGently() {
        var turn = held(at: 30)
        turn.release(velocity: 0, at: start, animated: true)
        #expect(turn.isSettling)
        #expect(turn.angle(at: start) == 30)
        let steps = stride(from: 0.0, through: 1.3, by: 0.05).map { turn.angle(at: after($0)) }
        #expect(zip(steps, steps.dropFirst()).allSatisfy { $0 >= $1 })
        #expect(steps.allSatisfy { $0 >= 0 })
        // No visible jump when the spring hands over to the resting angle.
        #expect(abs(turn.angle(at: after(CoverTurn.settleDuration - 0.001))) < 0.05)
    }

    @Test("A flick carries it over, but never more than half a turn")
    func flick() {
        var turn = held(at: 20)
        turn.release(velocity: 600, at: start, animated: true)
        #expect(turn.facing == .back)
        #expect(turn.angle(at: after(2)) == 180)

        var hard = held(at: 0)
        hard.release(velocity: -100_000, at: start, animated: true)
        #expect(hard.angle(at: after(2)) == -180)
    }

    @Test("Caught mid-settle, the angle on screen is the one that is held")
    func caught() {
        var turn = held(at: 170)
        turn.faceForward(at: start, animated: true)
        let seen = turn.angle(at: after(0.1))
        #expect(seen > 0 && seen < 170)
        turn.hold(seen)
        #expect(!turn.isSettling)
        #expect(turn.angle(at: after(5)) == seen)
    }

    @Test("A date from before the settle shows where it started, not a wild angle")
    func staleDate() {
        var turn = held(at: 30)
        turn.release(velocity: 0, at: start, animated: true)
        #expect(turn.angle(at: after(-60)) == 30)
    }

    @Test("Facing forward takes the shorter way round", arguments: [
        (170.0, 0.0), (190, 360), (-190, -360), (725, 720),
    ])
    func faceForward(from angle: Double, expected: Double) {
        var turn = held(at: angle)
        turn.faceForward(at: start, animated: true)
        #expect(turn.angle(at: after(2)) == expected)
        #expect(turn.facing == .front)
    }

    @Test("Turning over goes to the back, then to the front again")
    func turnOver() {
        var turn = held(at: 360)
        turn.turnOver(at: start, animated: true)
        #expect(turn.facing == .back)
        #expect(turn.angle(at: after(2)) == 540)
        turn.turnOver(at: after(2), animated: true)
        #expect(turn.facing == .front)
    }

    @Test("Under Reduce Motion it stays where it is left and jumps when asked")
    func reduceMotion() {
        var turn = held(at: 30)
        turn.release(velocity: 900, at: start, animated: false)
        #expect(!turn.isSettling)
        #expect(turn.angle(at: start) == 30)
        turn.turnOver(at: start, animated: false)
        #expect(!turn.isSettling)
        #expect(turn.angle(at: start) == 180)
        turn.faceForward(at: start, animated: false)
        #expect(!turn.isSettling)
        #expect(turn.facing == .front)
    }

    @Test("Which side is named", arguments: [
        (0.0, CoverTurn.Facing.front), (-60, .front), (90, .side), (-90, .side), (180, .back), (-170, .back), (400, .front),
    ])
    func facing(angle: Double, expected: CoverTurn.Facing) {
        #expect(held(at: angle).facing == expected)
    }
}

@Suite("Rotating cover: the book's faces")
struct CoverBoxTests {
    private let box = CoverBox(size: CGSize(width: 200, height: 300), spineOnRight: true)

    /// Where a point of a face, measured from its top-left corner, lands from the book's center.
    private func place(_ x: CGFloat, _ y: CGFloat, _ face: CoverBox.Face, angle: Double, in box: CoverBox) -> CGPoint {
        let m = box.transform(face, angle: angle)
        let w = x * m.m14 + y * m.m24 + m.m44
        let own = box.faceSize(face)
        return CGPoint(x: (x * m.m11 + y * m.m21 + m.m41) / w - own.width / 2,
                       y: (x * m.m12 + y * m.m22 + m.m42) / w - own.height / 2)
    }

    @Test("Facing forward, the front lies exactly on the flat cover")
    func frontIsFlat() {
        for (x, y) in [(0.0, 0.0), (200, 0), (0, 300), (200, 300)] {
            let point = place(x, y, .front, angle: 0, in: box)
            #expect(abs(point.x - (x - 100)) < 0.001)
            #expect(abs(point.y - (y - 150)) < 0.001)
        }
        #expect(CoverBox.Face.allCases.filter { box.isVisible($0, angle: 0) } == [.front])
    }

    @Test("Turned half way round, only the back shows, the right way round")
    func back() {
        #expect(CoverBox.Face.allCases.filter { box.isVisible($0, angle: 180) } == [.back])
        #expect(place(0, 0, .back, angle: 180, in: box).x < 0)
        #expect(place(200, 0, .back, angle: 180, in: box).x > 0)
    }

    @Test("Dragging toward the binding's far side brings the spine round")
    func spineSide() {
        #expect(box.isVisible(.spine, angle: -60))
        #expect(!box.isVisible(.spine, angle: 60))
        #expect(box.isVisible(.pages, angle: 60))
        let leftBound = CoverBox(size: box.size, spineOnRight: false)
        #expect(leftBound.isVisible(.spine, angle: 60))
        #expect(!leftBound.isVisible(.spine, angle: -60))
    }

    @Test("Neighboring faces share an edge at every angle", arguments: [-150.0, -75, -30, -10])
    func facesMeet(angle: Double) {
        // The front's right edge is the spine's left edge, and the spine's right the back's left.
        for y in [0.0, 300] {
            let front = place(200, y, .front, angle: angle, in: box)
            let spineLeft = place(0, y, .spine, angle: angle, in: box)
            let spineRight = place(box.depth, y, .spine, angle: angle, in: box)
            let back = place(0, y, .back, angle: angle, in: box)
            #expect(hypot(front.x - spineLeft.x, front.y - spineLeft.y) < 0.001)
            #expect(hypot(spineRight.x - back.x, spineRight.y - back.y) < 0.001)
        }
    }

    @Test("Something always shows, and a face stops showing exactly when it is edge-on")
    func visibility() {
        for angle in stride(from: -360.0, through: 360, by: 1) {
            #expect(CoverBox.Face.allCases.contains { box.isVisible($0, angle: angle) })
            for face in CoverBox.Face.allCases {
                let width = place(box.faceSize(face).width, 150, face, angle: angle, in: box).x
                    - place(0, 150, face, angle: angle, in: box).x
                #expect(box.isVisible(face, angle: angle) == (width > 0))
            }
        }
    }
}
