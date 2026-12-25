//
//  MangaCoverCard.swift
//  Etoki
//
//  A cover card in the "Ink & Seal" voice: hairline-framed art (like a printed
//  plate), a serif title, and a monospaced metadata stamp.
//

import SwiftUI

/// How big the Library's covers are. The other grids keep the standard size.
enum LibraryCoverSize: String, CaseIterable, Identifiable {
    case small, standard, large

    static let storageKey = "library.coverSize"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .small: return "Small"
        case .standard: return "Standard"
        case .large: return "Large"
        }
    }
}

/// The cover grid's column widths, shared by Library, See all and search results.
enum CoverGrid {
    /// Three across on an iPhone, down to 375 points wide. Wider on an iPad, and wider again at accessibility text sizes,
    /// where a phone-width cover has no room for its title.
    static func coverWidths(isRegularWidth: Bool, isAccessibilitySize: Bool) -> ClosedRange<CGFloat> {
        switch (isRegularWidth, isAccessibilitySize) {
        case (false, false): 100...180
        case (false, true): 130...240
        case (true, false): 150...220
        case (true, true): 220...320
        }
    }

    /// Four or two across on an iPhone. Accessibility text sizes need the room, so there `small`
    /// is the standard size.
    static func coverWidths(size: LibraryCoverSize, isRegularWidth: Bool, isAccessibilitySize: Bool) -> ClosedRange<CGFloat> {
        switch (size, isRegularWidth) {
        case (.small, false) where !isAccessibilitySize: return 72...130
        case (.small, true) where !isAccessibilitySize: return 110...150
        case (.large, false): return 150...260
        case (.large, true): return 220...320
        default: return coverWidths(isRegularWidth: isRegularWidth, isAccessibilitySize: isAccessibilitySize)
        }
    }

    static func columns(size: LibraryCoverSize = .standard, isRegularWidth: Bool, isAccessibilitySize: Bool) -> [GridItem] {
        let widths = coverWidths(size: size, isRegularWidth: isRegularWidth, isAccessibilitySize: isAccessibilitySize)
        return [GridItem(.adaptive(minimum: widths.lowerBound, maximum: widths.upperBound), spacing: Gutter.rail)]
    }
}

struct MangaCoverCard: View {
    let title: String          // Title shown under the cover
    let coverURL: URL?         // Remote cover URL (may be nil)
    /// The Listing shown, so its Work's chosen cover can stand in; nil for catalogue art.
    var listing: ListingKey? = nil
    var alsoKnownAs: String? = nil // The name a search matched, when `title` is another one
    var stamp: String? = nil   // Optional metadata stamp, e.g. "CH·012" or "NEW"
    var stampTinted = false    // Draw the stamp in the seal color
    var badge: String? = nil   // Top-left unread count; the rendered label states its meaning.
    var isPinned = false       // Kept at the front of the Library
    var fill = false           // Fill the grid cell's width (3-up grid) vs. fixed 128pt rail card

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Framed cover plate.
            coverBox
                .overlay(
                    WorkCoverImage(listing: listing, ownURL: coverURL) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFill()
                        case .failure:
                            CoverPlaceholder()
                        case .empty:
                            CoverPlaceholder(showsSpinner: coverURL != nil)
                        @unknown default:
                            CoverPlaceholder()
                        }
                    }
                )
                .clipShape(RoundedRectangle(cornerRadius: Gutter.cardRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: Gutter.cardRadius)
                        .strokeBorder(Ink.hairline, lineWidth: 1)
                )
                .overlay(alignment: .topLeading) {
                    if let badge {
                        Text("\(badge) unread")
                            .font(.inkMeta(10, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            // It grows with the reader's text size, then shrinks to stay on the cover.
                            .minimumScaleFactor(0.5)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(
                                Capsule()
                                    .fill(Ink.sealFill)
                            )
                            .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                            .padding(6)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(Ink.sealFill))
                            .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                            .padding(6)
                    }
                }
                .shadow(color: Color.black.opacity(0.10), radius: 6, x: 0, y: 3)

            // Title — always reserves two lines so the stamp below aligns
            // across cards regardless of how long each title is.
            Text(title)
                .font(.system(.footnote, design: .serif).weight(.semibold))
                .foregroundStyle(Ink.primary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 2, reservesSpace: true)

            if let alsoKnownAs {
                Text(alsoKnownAs)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 2)
            }

            // Metadata stamp.
            if let stamp {
                InkStamp(text: stamp, tinted: stampTinted)
            }
        }
        // A set width, not a maximum: inside a sideways scroll view a maximum lets the text
        // measure itself on one line and then wrap, so the last line was cut off.
        .frame(width: fill ? nil : Gutter.coverWidth, alignment: .leading)
        .frame(maxWidth: fill ? .infinity : nil, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        [title, isPinned ? "pinned" : nil, alsoKnownAs.map { "also known as \($0)" }, badge.map { "\($0) unread chapters" }, stamp]
            .compactMap { $0 }
            .joined(separator: ", ")
    }

    /// The sized, clipped box the cover art fills. In `fill` mode the grid cell
    /// drives the width and the height follows the cover aspect ratio; otherwise
    /// it's the fixed rail-card size.
    @ViewBuilder private var coverBox: some View {
        if fill {
            Color.clear
                .aspectRatio(Gutter.coverWidth / Gutter.coverHeight, contentMode: .fit)
                .frame(maxWidth: .infinity)
        } else {
            Color.clear
                .frame(width: Gutter.coverWidth, height: Gutter.coverHeight)
        }
    }
}
