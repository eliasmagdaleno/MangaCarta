import UIKit

/// Receives pixels only; publishing has no network-capable image operation.
enum WidgetCoverRenderer {
    static func jpeg(_ image: UIImage) -> Data? {
        guard image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = min(1, 240 / image.size.width, 360 / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let thumbnail = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        for quality in [0.7, 0.5] {
            if let data = thumbnail.jpegData(compressionQuality: quality), data.count <= 48 * 1024 { return data }
        }
        return nil
    }
}
