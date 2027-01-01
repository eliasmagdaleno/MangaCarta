//
//  DisplayRegions.swift
//  Etoki
//
//  Measures the fold and cameras `FoldLayout` works from. Only iOS 27.1 reports them, and only
//  that SDK can ask; anywhere else there are none.
//

import SwiftUI

extension GeometryProxy {
    var displayRegions: DisplayRegions {
        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            return DisplayRegions(hasFold: !reservedRegions(kind: .division, options: .includeInactive).isEmpty,
                                  covered: reservedRegions(kind: .occlusion).map(\.frame))
        }
        #endif
        return DisplayRegions()
    }
}

/// The shape of everything side by side on a page: each part's width over its height, added up.
private struct PageAspectKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value += nextValue() }
}

/// As wide as the view and far taller, so only the sides cut anything off.
private struct SideClip: Shape {
    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: 0, dy: -2000)) }
}

extension View {
    /// Stops a sideways row at its own edges. Not `clipped()`: iOS draws a page's large title inside
    /// its first scroll view, so clipping the top of one hides the title.
    func clippedAtSides() -> some View { clipShape(SideClip()) }

    /// Reports a drawn page's shape to the `CameraClearance` around it.
    func reportsPageAspect() -> some View {
        background(GeometryReader { geo in
            Color.clear.preference(key: PageAspectKey.self,
                                   value: geo.size.height > 0 ? geo.size.width / geo.size.height : 0)
        })
    }
}

/// Draws a page, or a pair, clear of the camera. Scaling to fit keeps a page's shape, so moving it
/// never changes the answer.
struct CameraClearance<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var aspect: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let area = FoldLayout.pageArea(in: geo.size, aspect: aspect, covered: geo.displayRegions.covered)
            content
                .frame(width: area.width, height: area.height)
                .position(x: area.midX, y: area.midY)
        }
        .onPreferenceChange(PageAspectKey.self) { aspect = $0 }
    }
}
