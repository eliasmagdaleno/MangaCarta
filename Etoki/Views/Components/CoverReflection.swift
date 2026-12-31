//
//  CoverReflection.swift
//  Etoki
//
//  The short fading reflection under a cover that stands on the page (`DESIGN.md`, "Cover Reflection").
//

import SwiftUI

struct CoverReflection<Plate: View>: View {
    /// The room to leave under a cover, with the small gap above the reflection.
    static var height: CGFloat { 28 }
    static var gap: CGFloat { 2 }

    /// The cover as it is drawn above, at its full size and without its shadow.
    let plate: Plate

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        plate
            .scaleEffect(y: -1)
            .frame(height: Self.height - Self.gap, alignment: .top)
            .clipped()
            // Near-black paper swallows the light strength.
            .mask(LinearGradient(colors: [.black.opacity(colorScheme == .dark ? 0.4 : 0.22), .clear],
                                 startPoint: .top, endPoint: .bottom))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
