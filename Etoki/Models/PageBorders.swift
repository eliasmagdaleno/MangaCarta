//
//  PageBorders.swift
//  Etoki
//
//  Finds the empty margin around a scanned page, so the reader can leave it out and draw the art
//  larger. Pure: it works on brightness values, and the caller decides whether to use the answer.
//

import CoreGraphics
import Foundation

enum PageBorders {
    /// Pages are examined at this size. Speckles smaller than a pixel here disappear by averaging.
    static let sampleWidth = 240
    /// How far a pixel may be from the margin's own brightness and still count as margin.
    static let tolerance = 24
    /// Only near-white and near-black count as margin, so flat artwork is never cut.
    static let darkest = 32, lightest = 223
    /// How much of a line may differ, for dust and scanner noise.
    static let noise = 0.005
    /// Never remove more than this share of the page from one side. A page emptier than that is
    /// composed that way: a caption alone on black, say.
    static let most = 0.3
    /// Cutting less than this in total is not worth moving the page for.
    static let least = 0.03

    /// The part of the page inside its margins, in shares of its size, or `nil` to keep all of it.
    ///
    /// `pixels` are brightness values, 0 to 255, in rows from the top.
    static func content(pixels: [UInt8], width: Int, height: Int) -> CGRect? {
        guard width > 8, height > 8, pixels.count == width * height else { return nil }

        /// How many lines, going in from one side, are the same empty shade as the outermost one.
        func margin(limit: Int, length: Int, at pixel: (_ line: Int, _ along: Int) -> Int) -> Int {
            let shades = (0..<length).map { pixels[pixel(0, $0)] }.sorted()
            let shade = Int(shades[length / 2])
            guard shade <= darkest || shade >= lightest else { return 0 }
            let allowed = Int(Double(length) * noise)
            for line in 0..<limit {
                var different = 0
                for along in 0..<length where abs(Int(pixels[pixel(line, along)]) - shade) > tolerance {
                    different += 1
                    if different > allowed { return line }
                }
            }
            return limit
        }

        let tall = Int(Double(height) * most), wide = Int(Double(width) * most)
        let top = margin(limit: tall, length: width) { $0 * width + $1 }
        let bottom = margin(limit: tall, length: width) { (height - 1 - $0) * width + $1 }
        let left = margin(limit: wide, length: height) { $1 * width + $0 }
        let right = margin(limit: wide, length: height) { $1 * width + (width - 1 - $0) }
        // A page that is empty as far as the limit on every side is blank, or nearly.
        guard !(top == tall && bottom == tall && left == wide && right == wide) else { return nil }

        // One line is given back, so the edge of the art is never shaved.
        func kept(_ lines: Int, of size: Int) -> Double { Double(max(lines - 1, 0)) / Double(size) }
        let x = kept(left, of: width), y = kept(top, of: height)
        let x2 = 1 - kept(right, of: width), y2 = 1 - kept(bottom, of: height)
        guard x + (1 - x2) >= least || y + (1 - y2) >= least else { return nil }
        return CGRect(x: x, y: y, width: x2 - x, height: y2 - y)
    }

    /// `image` without its empty margin, or `nil` when there is none worth removing.
    static func trimmed(_ image: CGImage) -> CGImage? {
        guard image.width > 8, image.height > 8 else { return nil }
        let width = min(sampleWidth, image.width)
        let height = max(Int((Double(image.height) / Double(image.width) * Double(width)).rounded()), 1)
        // A strip is many screens tall and has no margin of its own.
        guard height <= sampleWidth * 4 else { return nil }
        var pixels = [UInt8](repeating: 255, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn, let content = content(pixels: pixels, width: width, height: height) else { return nil }
        let size = CGSize(width: image.width, height: image.height)
        let cut = CGRect(x: content.minX * size.width, y: content.minY * size.height,
                         width: content.width * size.width, height: content.height * size.height).integral
        return image.cropping(to: cut)
    }
}
