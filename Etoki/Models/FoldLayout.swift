//
//  FoldLayout.swift
//  Etoki
//
//  Where pages go on a screen that folds, or that has a camera in it. Pure, so the rules are
//  tested without a device; `DisplayRegions.swift` measures what they are given.
//

import CoreGraphics

/// What of a view's own area the hardware takes.
struct DisplayRegions: Equatable, Sendable {
    /// The view is on a screen that folds, whether or not it is bent right now.
    var hasFold = false
    /// What covers the screen, in the view's coordinates: cameras, and the corner the clock sits in.
    var covered: [CGRect] = []
}

/// Which screen of a device that folds a view fills.
enum FoldPosture: Equatable, Sendable {
    /// The inner screen, flat or bent.
    case open
    /// The outer screen.
    case closed
}

enum FoldLayout {
    /// Remembers that this device folds: Settings can be open on the outer screen, which does not say so.
    static let deviceFoldsKey = "device.folds"

    private static let cameraMargin: CGFloat = 8

    /// How wide a vertical chapter is. On an open fold held sideways a full-width strip shows only
    /// about half a page; `nil` fills the width.
    static func stripWidth(in size: CGSize, hasFold: Bool) -> CGFloat? {
        let width = (size.height * 0.75).rounded()
        return hasFold && width > 0 && width < size.width ? width : nil
    }

    /// Which screen a view filling `size` is on, or `nil` when that cannot be told: on any other
    /// device, beside another app, or for the moment iOS takes to change screens. Only the outer
    /// screen has its camera in the picture. A phone that does not fold can too, so `closed` counts
    /// only after `open`.
    static func posture(in size: CGSize, regions: DisplayRegions) -> FoldPosture? {
        if regions.hasFold { return .open }
        return cameras(in: size, covered: regions.covered).isEmpty ? nil : .closed
    }

    /// The system also reserves the clock's corner, which comes and goes with the reader's controls
    /// and reaches the edge. A camera has screen all round it.
    private static func cameras(in size: CGSize, covered: [CGRect]) -> [CGRect] {
        covered.filter { $0.minX > 0 && $0.minY > 0 && $0.maxX < size.width && $0.maxY < size.height }
    }

    /// The part of `size` to draw a page in, so that no camera covers it. Everything, when a page of
    /// this shape (width over height) misses the cameras anyway. Otherwise it gives up the one edge
    /// that leaves the page largest.
    static func pageArea(in size: CGSize, aspect: CGFloat, covered: [CGRect]) -> CGRect {
        let whole = CGRect(origin: .zero, size: size)
        let cameras = cameras(in: size, covered: covered).map { $0.insetBy(dx: -cameraMargin, dy: -cameraMargin) }
        guard aspect > 0, let first = cameras.first else { return whole }
        let camera = cameras.dropFirst().reduce(first) { $0.union($1) }
        func page(in area: CGRect) -> CGRect {
            let width = min(area.width, area.height * aspect)
            let height = width / aspect
            return CGRect(x: area.midX - width / 2, y: area.midY - height / 2, width: width, height: height)
        }
        guard cameras.contains(where: { $0.intersects(page(in: whole)) }) else { return whole }
        let areas = [
            CGRect(x: 0, y: camera.maxY, width: size.width, height: size.height - camera.maxY),
            CGRect(x: 0, y: 0, width: size.width, height: camera.minY),
            CGRect(x: 0, y: 0, width: camera.minX, height: size.height),
            CGRect(x: camera.maxX, y: 0, width: size.width - camera.maxX, height: size.height)
        ].filter { $0.width > 0 && $0.height > 0 }
        return areas.max { page(in: $0).width < page(in: $1).width } ?? whole
    }
}
