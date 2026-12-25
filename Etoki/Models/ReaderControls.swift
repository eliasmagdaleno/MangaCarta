//
//  ReaderControls.swift
//  Etoki
//
//  The reader's comfort settings and the rules behind its page controls. Pure, so the rules
//  that decide what a tap or a slider does are tested without a screen.
//

import Foundation

/// `UserDefaults` keys for the reader's settings. One set for every title: unlike the reading
/// mode (ADR-0026), these describe the reader and their room, not the work.
enum ReaderSettingsKey {
    static let keepScreenOn = "reader.keepScreenOn"
    static let tapSidesToTurn = "reader.tapSidesToTurn"
    static let background = "reader.background"
    static let dimPages = "reader.dimPages"
    static let twoPages = "reader.twoPages"
    static let firstPageAlone = "reader.firstPageAlone"
    static let cropBorders = "reader.cropBorders"
    static let rotation = "reader.rotation"
}

/// What shows around a page that does not fill the screen.
enum ReaderBackground: String, CaseIterable, Identifiable {
    /// Follows the app's appearance.
    case paper
    case black
    case white

    var id: String { rawValue }

    var label: String {
        switch self {
        case .paper: return "Match the app"
        case .black: return "Black"
        case .white: return "White"
        }
    }
}

enum ReaderControls {
    /// How much of the width, on each side, turns the page. The middle keeps showing and
    /// hiding the controls, and has to stay easy to hit.
    static let sideWidth = 0.25

    /// How much black `dimPages` lays over the page.
    static let dimOpacity = 0.35

    /// The pager index a tap should move to, or `nil` when the tap should show or hide the
    /// controls instead.
    ///
    /// `fraction` is how far across the page the tap landed, `nil` while it is zoomed in.
    /// `current` counts in reading order in both paged modes (right-to-left reverses the
    /// pager, not the numbers), so only the side changes meaning.
    static func turn(fraction: Double?, mode: ReadingMode, enabled: Bool,
                     current: Int, stops: [Int]) -> Int? {
        guard enabled, mode.isPaged, let fraction else { return nil }
        let isLeft = fraction < sideWidth
        guard isLeft || fraction > 1 - sideWidth else { return nil }
        return step(forward: isLeft == (mode == .rightToLeft), current: current, stops: stops)
    }

    /// The next or previous pager index, or `nil` at either end. `stops` are the indices the pager
    /// rests on, in reading order; with two pages side by side it skips every second one.
    static func step(forward: Bool, current: Int, stops: [Int]) -> Int? {
        guard let here = stops.lastIndex(where: { $0 <= current }) else { return nil }
        let target = forward ? here + 1 : here - 1
        return stops.indices.contains(target) ? stops[target] : nil
    }

    /// The page the slider shows for the pager's position, which can sit on a card before the
    /// first page or after the last.
    static func sliderPage(current: Int, pageCount: Int) -> Int {
        min(max(current, 0), max(pageCount - 1, 0))
    }
}
