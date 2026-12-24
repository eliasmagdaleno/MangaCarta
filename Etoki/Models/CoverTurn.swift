//
//  CoverTurn.swift
//  Etoki
//
//  The arithmetic behind the rotating cover: which way the book faces at any moment, where it
//  comes to rest, and where each of its faces lands on screen. No views, so it is unit tested.
//

import Foundation
import QuartzCore

/// How far the book is turned, in degrees. 0 faces forward; turning right is positive.
///
/// A settle is a function of time rather than a SwiftUI animation, so a finger that catches the
/// book part way through takes hold of the angle on screen, not the one it was heading for.
struct CoverTurn: Equatable {
    enum Facing: String { case front = "Front", side = "Side", back = "Back" }

    /// How long a settle takes. By then the spring is within a twentieth of a degree.
    static let settleDuration: TimeInterval = 1.2
    /// Released within this many degrees of the front or back, the book squares up to it.
    /// Anywhere else it stays as left, so the spine can be looked at.
    static let squareUpRange: Double = 40
    /// How long a flick keeps going, as seconds of its release speed.
    private static let coast: Double = 0.25
    /// Critically damped: it eases in and never swings past.
    private static let springRate: Double = 9

    private struct Settle: Equatable {
        let from: Double
        let velocity: Double
        let start: Date
    }

    private var target: Double = 0
    private var settle: Settle?

    var isSettling: Bool { settle != nil }

    func angle(at date: Date) -> Double {
        guard let settle else { return target }
        // A paused timeline hands over an old date, from before the settle began.
        let time = max(0, date.timeIntervalSince(settle.start))
        guard time < Self.settleDuration else { return target }
        let offset = settle.from - target
        let rise = settle.velocity + Self.springRate * offset
        return target + (offset + rise * time) * exp(-Self.springRate * time)
    }

    /// The face the reader mostly sees once the book is at rest.
    var facing: Facing {
        let away = abs(Self.wrapped(target))
        if away < 75 { return .front }
        return away > 105 ? .back : .side
    }

    /// Follows a finger, or stops where it is.
    mutating func hold(_ angle: Double) {
        target = angle
        settle = nil
    }

    /// Lets go at `velocity` degrees a second. Without `animated` the book stays exactly where
    /// it was left: under Reduce Motion it never moves on its own.
    mutating func release(velocity: Double, at date: Date, animated: Bool) {
        let from = angle(at: date)
        guard animated else { return hold(from) }
        // At most half a turn, however hard the flick.
        let carried = from + min(max(velocity * Self.coast, -180), 180)
        move(to: Self.rest(near: carried), velocity: velocity, at: date, animated: true)
    }

    /// Back to the front, by the shorter way round.
    mutating func faceForward(at date: Date, animated: Bool) {
        let from = angle(at: date)
        move(to: from - Self.wrapped(from), velocity: 0, at: date, animated: animated)
    }

    /// Shows the other side: the back from the front, and the front from anywhere else.
    mutating func turnOver(at date: Date, animated: Bool) {
        guard facing == .front else { return faceForward(at: date, animated: animated) }
        let from = angle(at: date)
        move(to: from - Self.wrapped(from) + 180, velocity: 0, at: date, animated: animated)
    }

    mutating func finishSettling() { settle = nil }

    private mutating func move(to angle: Double, velocity: Double, at date: Date, animated: Bool) {
        let from = self.angle(at: date)
        target = angle
        settle = animated && from != angle ? Settle(from: from, velocity: velocity, start: date) : nil
    }

    static func rest(near angle: Double) -> Double {
        let square = (angle / 180).rounded() * 180
        return abs(angle - square) <= squareUpRange ? square : angle
    }

    /// The same direction, from -180 to 180.
    static func wrapped(_ angle: Double) -> Double { angle.remainder(dividingBy: 360) }
}

/// A closed book as a box. Facing forward, its front sits exactly on the flat cover it was
/// lifted from; perspective only shows once it turns.
struct CoverBox: Equatable {
    enum Face: CaseIterable { case front, back, spine, pages }

    let size: CGSize
    /// Manga that reads right to left is bound on the right of its front cover.
    let spineOnRight: Bool

    var depth: CGFloat { size.width * 0.1 }
    private var eye: CGFloat { max(size.width, size.height) * 3 }

    func faceSize(_ face: Face) -> CGSize {
        switch face {
        case .front, .back: return size
        case .spine, .pages: return CGSize(width: depth, height: size.height)
        }
    }

    /// The angle between a face and the reader, in degrees, when the book is turned by `angle`.
    private func heading(_ face: Face, angle: Double) -> Double {
        switch face {
        case .front: return angle
        case .back: return angle + 180
        case .spine: return angle + (spineOnRight ? 90 : -90)
        case .pages: return angle + (spineOnRight ? -90 : 90)
        }
    }

    private func distance(_ face: Face) -> CGFloat {
        switch face {
        case .front, .back: return depth / 2
        case .spine, .pages: return size.width / 2
        }
    }

    /// Whether the face points at the eye, allowing for perspective. Visible faces of a box
    /// never overlap, so this is all the depth sorting there is.
    func isVisible(_ face: Face, angle: Double) -> Bool {
        cos(heading(face, angle: angle) * .pi / 180) * (eye + depth / 2) > distance(face)
    }

    /// 0 for a face square to the reader, up to 1 for one seen edge-on.
    func shade(_ face: Face, angle: Double) -> Double {
        1 - max(0, cos(heading(face, angle: angle) * .pi / 180))
    }

    /// Places a face whose own center is the book's center. Coordinates start at that face's
    /// top-left corner, as SwiftUI's `projectionEffect` expects.
    func transform(_ face: Face, angle: Double) -> CATransform3D {
        let own = faceSize(face)
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / eye
        return [
            CATransform3DMakeTranslation(-own.width / 2, -own.height / 2, distance(face)),
            CATransform3DMakeRotation(heading(face, angle: angle) * .pi / 180, 0, 1, 0),
            CATransform3DMakeTranslation(0, 0, -depth / 2),
            perspective,
            CATransform3DMakeTranslation(own.width / 2, own.height / 2, 0),
        ].reduce(CATransform3DIdentity, CATransform3DConcat)
    }
}
