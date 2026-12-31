//
//  DetailStamps.swift
//  Etoki
//

import CoreGraphics

/// The short facts under a title's author. A status nobody gave is left out: "Unknown" tells the
/// reader nothing.
struct DetailStamp: Hashable {
    enum Kind { case year, status, rating }
    let kind: Kind
    let text: String
}

enum DetailStamps {
    static func stamps(year: Int?, status: String, rating: String?) -> [DetailStamp] {
        let known = status.lowercased() == "unknown" ? "" : status
        return [DetailStamp(kind: .year, text: year.map { String($0) } ?? ""),
                DetailStamp(kind: .status, text: known.capitalized),
                DetailStamp(kind: .rating, text: (rating ?? "").capitalized)].filter { !$0.text.isEmpty }
    }
}

/// How large the title page draws its cover.
enum TitleCoverSize {
    /// `pageHeight` is what the bars leave free. A short screen gets a smaller cover, so the button
    /// under it stays in view.
    static func size(pageHeight: CGFloat, isWide: Bool) -> CGSize {
        let height = min(max(pageHeight * 0.44, 180), isWide ? 360 : 300).rounded()
        return CGSize(width: (height * 2 / 3).rounded(), height: height)
    }
}
