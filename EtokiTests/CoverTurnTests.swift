import Foundation
import SceneKit
import Testing
import UIKit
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

@MainActor
@Suite("Rotating cover: the book")
struct CoverBookModelTests {
    /// The corners of a part where it stands in the scene, facing forward.
    private func bounds(_ name: String, of model: CoverBookModel) throws -> (min: SCNVector3, max: SCNVector3) {
        let part = try #require(model.scene.rootNode.childNode(withName: name, recursively: true))
        let box = part.boundingBox
        let a = part.convertPosition(box.min, to: nil), b = part.convertPosition(box.max, to: nil)
        return (SCNVector3(min(a.x, b.x), min(a.y, b.y), min(a.z, b.z)), SCNVector3(max(a.x, b.x), max(a.y, b.y), max(a.z, b.z)))
    }

    @Test("The model in the app has every part")
    func loads() async throws {
        let model = try #require(await CoverBookModel.load())
        for name in CoverBookModel.partNames { _ = try bounds(name, of: model) }
    }

    @Test("Facing forward, the front lies exactly on the flat cover, whatever its shape", arguments: [0.55, 2.0 / 3, 0.8, 1])
    func frontIsFlat(aspect: Double) async throws {
        let model = try #require(await CoverBookModel.load())
        model.fit(aspect: aspect)
        let front = try bounds("Front", of: model)
        let half = Float(CoverBookModel.height * aspect / 2)
        #expect(abs(front.max.x - half) < 0.01, "the spine's rounded corner is all that lies beyond the front")
        #expect(abs(front.min.x + half) < 0.0001)
        #expect(abs(front.max.y - 0.75) < 0.0001 && abs(front.min.y + 0.75) < 0.0001)
        #expect(abs(front.max.z) < 0.0001)
        #expect(abs(model.spineSize.width - 0.134) < 0.001, "a 15 mm volume")
    }

    @Test("A wider cover does not make the book thicker")
    func thickness() async throws {
        let model = try #require(await CoverBookModel.load())
        let before = try bounds("Spine", of: model)
        model.fit(aspect: 1)
        let after = try bounds("Spine", of: model)
        #expect(abs((after.max.z - after.min.z) - (before.max.z - before.min.z)) < 0.0001)
        #expect(abs((after.max.x - after.min.x) - (before.max.x - before.min.x)) < 0.0001)
        #expect(after.max.x > before.max.x)
    }

    @Test("The cover is mapped straight across the front after it is fitted")
    func mapping() async throws {
        let model = try #require(await CoverBookModel.load())
        model.fit(aspect: 0.9)
        let front = try #require(model.scene.rootNode.childNode(withName: "Front", recursively: true)?.geometry)
        let source = try #require(front.sources(for: .texcoord).first)
        let across = source.data.withUnsafeBytes { bytes in
            (0..<source.vectorCount).map {
                bytes.loadUnaligned(fromByteOffset: source.dataOffset + $0 * source.dataStride, as: Float.self)
            }
        }
        #expect(abs(try #require(across.min())) < 0.001)
        #expect(abs(try #require(across.max()) - 1) < 0.01)
    }

    @Test("The spine is on the side the title is bound on", arguments: [true, false])
    func binding(onRight: Bool) async throws {
        let model = try #require(await CoverBookModel.load())
        model.dress(in: CoverJacket(image: nil, title: "A", spineOnRight: onRight, isLoading: false, isDark: false))
        let spine = try bounds("Spine", of: model)
        #expect(onRight ? spine.min.x > 0.4 : spine.max.x < -0.4)
    }

    @Test("Printing one book leaves another as it was")
    func independent() async throws {
        let first = try #require(await CoverBookModel.load())
        let second = try #require(await CoverBookModel.load())
        first.fit(aspect: 1)
        #expect(abs(try bounds("Front", of: second).min.x + 0.5) < 0.0001)
    }
}

@MainActor
@Suite("Rotating cover: the jacket")
struct CoverJacketTests {
    private func image(_ size: CGSize, left: UIColor = .red, right: UIColor = .blue) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            left.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            right.setFill()
            context.fill(CGRect(x: size.width / 2, y: 0, width: size.width / 2, height: size.height))
        }
    }

    private func jacket(_ image: UIImage?, isLoading: Bool = false, isDark: Bool = false) -> CoverJacket {
        CoverJacket(image: image, title: "A", spineOnRight: true, isLoading: isLoading, isDark: isDark)
    }

    @Test("Odd shapes are cropped from the middle, and a missing cover has the usual shape")
    func shapes() {
        #expect(jacket(nil).aspect == 2.0 / 3)
        #expect(jacket(image(CGSize(width: 70, height: 100))).aspect == 0.7)
        #expect(jacket(image(CGSize(width: 300, height: 100))).aspect == 1)
        #expect(jacket(image(CGSize(width: 20, height: 100))).aspect == 0.55)
        #expect(CoverJacket.crop(CGSize(width: 300, height: 100), to: 1) == CGRect(x: 100, y: 0, width: 100, height: 100))
        #expect(CoverJacket.crop(CGSize(width: 50, height: 200), to: 0.5) == CGRect(x: 0, y: 50, width: 50, height: 100))
    }

    @Test("The front keeps the cover's own pixels, up to a limit")
    func resolution() throws {
        let spine = CGSize(width: 0.13, height: 1.5)
        let front = try #require(jacket(image(CGSize(width: 200, height: 300))).printed(spineSize: spine)?.front)
        #expect(front.width == 200 && front.height == 300)
        let huge = try #require(jacket(image(CGSize(width: 2000, height: 3000))).printed(spineSize: spine)?.front)
        #expect(huge.height == 2048)
        #expect(jacket(nil).printed(spineSize: spine) != nil)
    }

    @Test("The spine takes the color of the side it is on")
    func edge() throws {
        let cover = image(CGSize(width: 200, height: 300))
        let right = try #require(CoverJacket.edgeColor(of: cover, aspect: 2 / 3, onRight: true))
        let left = try #require(CoverJacket.edgeColor(of: cover, aspect: 2 / 3, onRight: false))
        #expect(right.blue > 0.9 && right.red < 0.1)
        #expect(left.red > 0.9 && left.blue < 0.1)
    }

    @Test("The prevailing color is one the cover has, not a mix of all of them")
    func prevailing() throws {
        let red = JacketColor(red: 1, green: 0, blue: 0), blue = JacketColor(red: 0, green: 0, blue: 1)
        let color = try #require(JacketColor.prevailing(in: [red, blue, red, blue, red]))
        #expect(abs(color.red - 1) < 0.001 && color.blue == 0)
        #expect(JacketColor.prevailing(in: []) == nil)
        #expect(JacketColor.prevailing(in: [red, blue]) == JacketColor.prevailing(in: [blue, red]))
    }

    @Test("The title is readable on any color")
    func contrast() {
        let steps = stride(from: 0.0, through: 1, by: 0.1)
        for red in steps {
            for green in steps {
                for blue in steps {
                    let color = JacketColor(red: red, green: green, blue: blue)
                    #expect(color.contrast(with: color.ink) >= 4)
                }
            }
        }
    }

    @Test("Only a missing cover is printed again for loading or dark mode")
    func reprinting() {
        let cover = image(CGSize(width: 20, height: 30))
        #expect(jacket(cover) == jacket(cover, isLoading: true, isDark: true))
        #expect(jacket(nil) != jacket(nil, isLoading: true))
        #expect(jacket(nil) != jacket(nil, isDark: true))
    }
}
