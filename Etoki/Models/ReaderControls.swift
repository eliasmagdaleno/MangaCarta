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
    static let coverWhenClosed = "reader.coverWhenClosed"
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

/// What the reader has open, as far as its settings care.
struct ReaderShowing: Equatable {
    let mode: ReadingMode
    let isPair: Bool
    let isPDF: Bool
}

/// The line under a setting that does not work everywhere. With something open that it cannot
/// change, it says so first; Settings has nothing open and passes `nil`.
enum ReaderSettingNote {
    static func sideTaps(_ showing: ReaderShowing?) -> String {
        let rule = "Works in the two paged modes. The middle still shows and hides the controls."
        guard let showing, !showing.mode.isPaged else { return rule }
        return "No effect in Webtoon mode. " + rule
    }

    static func twoPages(_ showing: ReaderShowing?) -> String {
        let rule = "Shows two pages side by side in the paged modes, like an open book. A cover stays on its own."
        guard let showing, !showing.mode.isPaged else { return rule }
        return "No effect in Webtoon mode. " + rule
    }

    static func cropBorders(_ showing: ReaderShowing?) -> String {
        let rule = "Leaves out the blank margin around a single page in the paged modes. PDFs keep theirs."
        guard let showing else { return rule }
        if !showing.mode.isPaged { return "No effect in Webtoon mode. " + rule }
        if showing.isPDF { return "No effect on this PDF. " + rule }
        if showing.isPair { return "No effect on two pages side by side. " + rule }
        return rule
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
