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
        bar.largeTitleTextAttributes = [.font: serif(.largeTitle, weight: .bold)]
        // An inline bar has a fixed height, so its title stops growing where the system's does.
        let cap = UITraitCollection(preferredContentSizeCategory: min(
            UIApplication.shared.preferredContentSizeCategory, .extraExtraExtraLarge))
        bar.titleTextAttributes = [.font: serif(.headline, weight: .semibold, compatibleWith: cap)]
    }

    static func serif(_ style: UIFont.TextStyle, weight: UIFont.Weight,
                      compatibleWith traits: UITraitCollection? = nil) -> UIFont {
        let size = UIFont.preferredFont(forTextStyle: style, compatibleWith: traits).pointSize
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.serif) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }
}
