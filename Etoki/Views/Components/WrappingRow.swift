//
//  WrappingRow.swift
//  Etoki
//

import SwiftUI

/// Items side by side, moving to a new line when the next one does not fit.
struct WrappingRow: Layout {
    var spacing: CGFloat = 6
    /// Centers each line in the row, rather than only the row itself.
    var isCentered = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, arrange(subviews, width: bounds.width).frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = []
        var origin = CGPoint.zero
        var lineHeight: CGFloat = 0
        var lineStarts = [0]
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if origin.x > 0, origin.x + size.width > width {
                origin = CGPoint(x: 0, y: origin.y + lineHeight + spacing)
                lineHeight = 0
                lineStarts.append(frames.count)
            }
            frames.append(CGRect(origin: origin, size: size))
            origin.x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
        let widest = frames.map(\.maxX).max() ?? 0
        if isCentered, !frames.isEmpty {
            for (start, end) in zip(lineStarts, lineStarts.dropFirst() + [frames.count]) {
                let inset = (widest - frames[end - 1].maxX) / 2
                for index in start..<end { frames[index].origin.x += inset }
            }
        }
        return (CGSize(width: widest, height: origin.y + lineHeight), frames)
    }
}
