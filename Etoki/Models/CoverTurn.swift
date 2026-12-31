//
//  CoverTurn.swift
//  Etoki
//
//  The arithmetic behind the rotating cover: which way the book faces at any moment, and where
//  it comes to rest. No views, so it is unit tested.
//

import Foundation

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
