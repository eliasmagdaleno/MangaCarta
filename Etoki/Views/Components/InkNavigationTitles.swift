//
//  InkNavigationTitles.swift
//  Etoki
//

import UIKit

/// Serif titles in every navigation bar (DESIGN.md, Typography). SwiftUI has no way to set a
/// navigation title's font, so this goes through UIKit's appearance proxy. It sets the font
/// only: the bar's background and title color stay the system's.
@MainActor
enum InkNavigationTitles {
    static func install() {
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: serif(.largeTitle)]
        bar.titleTextAttributes = [.font: serif(.headline)]
    }

    /// Built from the text style's own descriptor, at size 0 ("the descriptor's size"), so the
    /// font keeps its text style and UIKit can rescale it when the reader changes text size. A
    /// font made from a point size is frozen, and fails the Dynamic Type audit.
    static func serif(_ style: UIFont.TextStyle) -> UIFont {
        let base = UIFontDescriptor.preferredFontDescriptor(withTextStyle: style)
        let serif = base.withDesign(.serif) ?? base
        return UIFont(descriptor: serif.withSymbolicTraits(.traitBold) ?? serif, size: 0)
    }
}
