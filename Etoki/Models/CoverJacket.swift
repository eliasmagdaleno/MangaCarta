//
//  CoverJacket.swift
//  Etoki
//
//  What the rotating cover's book is printed with: the cover on the front, and a spine and back
//  in a color taken from it, so any title looks like one printed jacket.
//

import SwiftUI

/// Everything the jacket depends on. The book is printed again when any of it changes.
struct CoverJacket: Equatable {
    let image: UIImage?
    let title: String
    let spineOnRight: Bool
    let isLoading: Bool
    let isDark: Bool

    init(image: UIImage?, title: String, spineOnRight: Bool, isLoading: Bool, isDark: Bool) {
        self.image = image
        self.title = title
        self.spineOnRight = spineOnRight
        // Only the stand-in for a missing cover depends on these.
        self.isLoading = image == nil && isLoading
        self.isDark = image == nil && isDark
    }

    /// Width over height. Odd shapes, such as a wide first page standing in for a cover, are cropped.
    var aspect: CGFloat {
        guard let image, image.size.width > 0, image.size.height > 0 else { return 2 / 3 }
        return min(max(image.size.width / image.size.height, 0.55), 1)
    }

    /// The part of an image of `size` that is left when it fills a cover of `aspect`, centered.
    static func crop(_ size: CGSize, to aspect: CGFloat) -> CGRect {
        let width = min(size.width, size.height * aspect)
        let height = min(size.height, size.width / aspect)
        return CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)
    }
}

// MARK: - Color

/// A color in sRGB, each part from 0 to 1.
struct JacketColor: Equatable {
    var red, green, blue: Double

    static let darkInk = JacketColor(red: 0x17 / 255, green: 0x14 / 255, blue: 0x0F / 255)
    static let lightInk = JacketColor(red: 1, green: 0xF8 / 255, blue: 0xEA / 255)

    /// The color most of the pixels are close to: the average of the fullest of 512 boxes. A plain
    /// average would turn a busy cover to mud.
    static func prevailing(in pixels: [JacketColor]) -> JacketColor? {
        func box(_ part: Double) -> Int { min(Int(part * 8), 7) }
        let boxes = Dictionary(grouping: pixels) { box($0.red) * 64 + box($0.green) * 8 + box($0.blue) }
        // Ties go to the lower box, so the same cover always gives the same color.
        guard let fullest = boxes.max(by: { ($0.value.count, $1.key) < ($1.value.count, $0.key) })?.value else { return nil }
        let share = 1 / Double(fullest.count)
        return fullest.reduce(JacketColor(red: 0, green: 0, blue: 0)) {
            JacketColor(red: $0.red + $1.red * share, green: $0.green + $1.green * share, blue: $0.blue + $1.blue * share)
        }
    }

    private var luminance: Double {
        func linear(_ part: Double) -> Double { part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    func contrast(with other: JacketColor) -> Double {
        let (light, dark) = (max(luminance, other.luminance), min(luminance, other.luminance))
        return (light + 0.05) / (dark + 0.05)
    }

    /// The lettering that reads best on this color.
    var ink: JacketColor { contrast(with: .darkInk) >= contrast(with: .lightInk) ? .darkInk : .lightInk }

    var uiColor: UIColor { UIColor(red: red, green: green, blue: blue, alpha: 1) }
}

// MARK: - Printing

@MainActor
extension CoverJacket {
    /// Tall enough for the largest iPad the book is shown on, without holding a huge scan twice.
    private static let printHeight: CGFloat = 2048

    /// The jacket's own color and the lettering on it.
    private var colors: (paper: UIColor, ink: UIColor) {
        if let image, let color = Self.edgeColor(of: image, aspect: aspect, onRight: spineOnRight) {
            return (color.uiColor, color.ink.uiColor)
        }
        let traits = UITraitCollection(userInterfaceStyle: isDark ? .dark : .light)
        return (UIColor(Ink.surfaceAlt).resolvedColor(with: traits), UIColor(Ink.primary).resolvedColor(with: traits))
    }

    func printed(spineSize: CGSize) -> CoverBookModel.Printing? {
        let colors = colors
        guard let front = front(), let spine = spine(size: spineSize, paper: colors.paper, ink: colors.ink),
              let back = back(paper: colors.paper) else { return nil }
        return CoverBookModel.Printing(front: front, spine: spine, back: back)
    }

    /// Redrawn rather than used as it came: that crops it, sets it upright and settles its format.
    private func front() -> CGImage? {
        guard let image else { return standIn() }
        let part = Self.crop(image.size, to: aspect)
        let scale = min(image.scale, Self.printHeight / max(part.height, 1))
        return Self.draw(CGSize(width: part.width * scale, height: part.height * scale)) { _ in
            image.draw(in: CGRect(x: -part.minX * scale, y: -part.minY * scale,
                                  width: image.size.width * scale, height: image.size.height * scale))
        }
    }

    private func back(paper: UIColor) -> CGImage? {
        let height: CGFloat = 1024
        return Self.draw(CGSize(width: height * aspect, height: height)) { context in
            paper.setFill()
            context.fill(CGRect(x: 0, y: 0, width: height * aspect, height: height))
        }
    }

    /// The same placeholder every other missing cover gets. While loading, the spinner is over it.
    private func standIn() -> CGImage? {
        let renderer = ImageRenderer(content: Group {
            if isLoading { Screentone() } else { CoverPlaceholder() }
        }
        .frame(width: 280, height: 420)
        .environment(\.colorScheme, isDark ? .dark : .light))
        renderer.scale = 3
        return renderer.cgImage
    }

    /// The title runs down the spine, as on any book.
    private func spine(size: CGSize, paper: UIColor, ink: UIColor) -> CGImage? {
        let height: CGFloat = 1536
        let width = height * size.width / size.height
        return Self.draw(CGSize(width: width, height: height)) { context in
            paper.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            let plain = UIFont.systemFont(ofSize: width * 0.5, weight: .bold)
            let font = plain.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: 0) } ?? plain
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            style.lineBreakMode = .byTruncatingTail
            context.translateBy(x: width / 2, y: height / 2)
            context.rotate(by: .pi / 2)
            let line = CGSize(width: height * 0.86, height: font.lineHeight)
            (title as NSString).draw(in: CGRect(x: -line.width / 2, y: -line.height / 2, width: line.width, height: line.height),
                                     withAttributes: [.font: font, .foregroundColor: ink, .paragraphStyle: style])
        }
    }

    /// Every side gets a faint gray edge, the hairline other covers have: without it a black book
    /// has no shape in dark mode, nor a white one in light.
    private static func draw(_ size: CGSize, _ actions: (CGContext) -> Void) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            renderer.cgContext.saveGState()
            actions(renderer.cgContext)
            renderer.cgContext.restoreGState()
            let line = size.height / 400
            UIColor(white: 0.5, alpha: 0.35).setStroke()
            renderer.cgContext.stroke(CGRect(origin: .zero, size: size).insetBy(dx: line / 2, dy: line / 2), width: line)
        }.cgImage
    }

    /// The prevailing color in the quarter of the cover beside the spine, so the jacket seems to
    /// carry on round the corner.
    static func edgeColor(of image: UIImage, aspect: CGFloat, onRight: Bool) -> JacketColor? {
        let (width, height) = (12, 48)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            let part = crop(image.size, to: aspect)
            let quarter = CGRect(x: onRight ? part.maxX - part.width / 4 : part.minX, y: part.minY,
                                 width: part.width / 4, height: part.height)
            context.interpolationQuality = .medium
            context.scaleBy(x: CGFloat(width) / quarter.width, y: CGFloat(height) / quarter.height)
            context.translateBy(x: -quarter.minX, y: -quarter.minY)
            UIGraphicsPushContext(context)
            image.draw(in: CGRect(origin: .zero, size: image.size))
            UIGraphicsPopContext()
            return true
        }
        guard drawn else { return nil }
        return JacketColor.prevailing(in: stride(from: 0, to: bytes.count, by: 4).map {
            JacketColor(red: Double(bytes[$0]) / 255, green: Double(bytes[$0 + 1]) / 255, blue: Double(bytes[$0 + 2]) / 255)
        })
    }
}
