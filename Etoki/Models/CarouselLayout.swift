import CoreGraphics
import Foundation

/// The For you carousel's arithmetic, apart from the view so it can be tested.
enum CarouselLayout {
    struct Placement: Equatable {
        /// Points from the carousel's center to the cover's center.
        var x: CGFloat
        /// Degrees the cover turns about its vertical axis; positive on the left side.
        var angle: Double
        var scale: CGFloat
    }

    /// Where a cover sits when it is `distance` places right of center (negative is left). Fractions
    /// are a drag in progress, so every value here has to be continuous.
    static func placement(distance: CGFloat, coverWidth: CGFloat) -> Placement {
        let side: CGFloat = distance < 0 ? -1 : 1
        let turn = min(abs(distance), 1)
        let beyond = max(abs(distance) - 1, 0)
        return Placement(x: side * coverWidth * (0.6 * turn + 0.28 * beyond),
                         angle: Double(-side * 52 * turn),
                         scale: 1 - 0.06 * turn)
    }

    /// Best pick in the middle and the rest fanning out in rank order, so both sides are full
    /// when Home opens. Ranks 0...4 come out as 3, 1, 0, 2, 4.
    static func fannedOut<ID>(_ ranked: [ID]) -> [ID] {
        let left = ranked.indices.filter { $0 % 2 == 1 }.reversed().map { ranked[$0] }
        let right = ranked.indices.filter { $0 % 2 == 0 }.map { ranked[$0] }
        return left + right
    }

    /// The order after the recommendations change. When titles only went away the rest keep their
    /// places; fanning out again would move covers from one side to the other.
    static func order<ID: Hashable>(previous: [ID], ranked: [ID]) -> [ID] {
        let kept = Set(ranked)
        guard !ranked.isEmpty, kept.isSubset(of: previous) else { return fannedOut(ranked) }
        return previous.filter(kept.contains)
    }

    /// The title to center after a change: the same one, or whatever took its place.
    static func center<ID: Hashable>(previous: [ID], current: ID?, order: [ID], ranked: [ID]) -> ID? {
        if let current, order.contains(current) { return current }
        guard let current, let old = previous.firstIndex(of: current),
              Set(order).isSubset(of: previous), !order.isEmpty else { return ranked.first }
        return order[min(old, order.count - 1)]
    }
}
