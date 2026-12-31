//
//  InkComponents.swift
//  Etoki
//
//  Reusable "Ink & Seal" building blocks: the screentone placeholder that
//  stands in for loading art, the section header, small
//  metadata labels, and empty-state scaffolding.
//

import SwiftUI

// MARK: - Screentone (halftone) placeholder

/// The signature motif: a halftone dot field, the way manga renders shading.
/// Used behind loading covers and pages instead of a flat gray box.
struct Screentone: View {
    var dot: CGFloat = 3
    var spacing: CGFloat = 7
    var color: Color = Ink.tertiary
    var opacity: Double = 0.35

    var body: some View {
        Canvas { context, size in
            let step = dot + spacing
            var y: CGFloat = spacing
            while y < size.height {
                var x: CGFloat = spacing
                while x < size.width {
                    let rect = CGRect(x: x, y: y, width: dot, height: dot)
                    context.fill(Path(ellipseIn: rect), with: .color(color.opacity(opacity)))
                    x += step
                }
                y += step
            }
        }
        .background(Ink.surfaceAlt)
    }
}

/// A spinner that cannot be silent.
///
/// Issue #109, checklist row 7.3. Every loading indicator in the app used to be a bare
/// `ProgressView()`, which reaches VoiceOver as a focus stop that says nothing — not what
/// is loading, not what will be there when it finishes. Seven of them.
///
/// The label is a required initialiser argument, so the fix is structural rather than a
/// sweep that has to be repeated: an unlabelled spinner is now the thing you have to go
/// out of your way to write. Say what is loading and from where — "Searching MangaDex",
/// not "Loading" — because a reader who cannot see the empty screen has only this
/// sentence to tell them the app is working rather than stuck.
///
/// `caption` is the visible text where a site already drew one; it is spoken through the
/// label like everything else, so the two cannot drift.
struct InkLoading: View {
    let label: String
    var caption: String?

    init(_ label: String, caption: String? = nil) {
        self.label = label
        self.caption = caption
    }

    var body: some View {
        VStack(spacing: 10) {
            ProgressView().tint(Ink.seal)
            if let caption {
                Text(caption)
                    .font(.inkMeta(11, weight: .medium))
                    .foregroundStyle(Ink.tertiary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}

/// A cover-shaped placeholder: screentone with a centered seal tick.
struct CoverPlaceholder: View {
    var showsSpinner = false

    var body: some View {
        Screentone()
            .overlay {
                if showsSpinner {
                    ProgressView().tint(Ink.seal)
                } else {
                    Image(systemName: "book.closed")
                        .font(.system(size: 22, weight: .regular))
                        .foregroundStyle(Ink.tertiary)
                }
            }
    }
}

// MARK: - Section header

/// A serif section title, with an optional plain line beneath it. Only pass a detail when it
/// states something the title doesn't (a count, why a section is empty).
struct InkSectionHeader: View {
    let title: String
    let detail: String?

    init(_ title: String, detail: String? = nil) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.inkDisplay(22))
                    .foregroundStyle(Ink.primary)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Gutter.page)
        // One stop, not two, and a stop the Headings rotor can find. The detail is the
        // value rather than part of the label: see `SectionHeaderPresentation` for the
        // four XCUITests that depend on the label being the title verbatim.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(presentation.accessibilityLabel)
        .accessibilityValue(presentation.accessibilityValue ?? "")
        .accessibilityAddTraits(.isHeader)
    }

    private var presentation: SectionHeaderPresentation {
        SectionHeaderPresentation(title: title, detail: detail)
    }
}

// MARK: - Metadata stamp

/// A short fact in plain text, such as a year or "New". Red only for new-chapter markers.
struct InkStamp: View {
    let text: String
    var tinted = false

    var body: some View {
        Text(text)
            .font(.inkMeta(11, weight: tinted ? .semibold : .regular))
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(tinted ? Ink.seal : Ink.secondary)
    }
}

/// One fact about a title in a rounded label. The words carry the meaning; the color only draws the eye.
struct DetailStampLabel: View {
    let stamp: DetailStamp

    var body: some View {
        Text(stamp.text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(colors.text)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 12).fill(colors.fill))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Ink.hairline, lineWidth: 1))
    }

    private var colors: (text: Color, fill: Color) {
        switch stamp.kind {
        case .year: (Ink.primary, Ink.surface)
        case .status: (Ink.seal, Ink.sealSoft)
        case .rating: (Ink.rating, Ink.ratingSoft)
        }
    }
}

// MARK: - Empty state

/// A calm, centered empty state for stubbed / unpopulated screens.
struct InkEmptyState: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    var secondaryActionTitle: String? = nil
    var secondaryAction: (() -> Void)? = nil
    /// A smaller third way forward, under the other two.
    var linkTitle: String?
    var linkAction: (() -> Void)?

    var body: some View {
        // Scrolls only when it does not fit: large text, or a phone on its side.
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Ink.background)
        .accessibilityElement(children: .contain)
    }

    private var content: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Ink.sealSoft)
                    .frame(width: 76, height: 76)
                Image(systemName: symbol)
                    .font(.system(size: 30, weight: .regular))
                    .foregroundStyle(Ink.seal)
            }
            // Decorative: the title says what the screen is, and VoiceOver would otherwise
            // read the symbol's raw name ("books.vertical").
            .accessibilityHidden(true)
            Text(title)
                .font(.inkDisplay(20))
                .foregroundStyle(Ink.primary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.system(.subheadline))
                .foregroundStyle(Ink.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            if let actionTitle, let action {
                // The frame and fill live inside the label: on a `.plain` button only the label
                // is the hit region, so styling the Button itself left just the text tappable.
                Button(action: action) {
                    Text(actionTitle)
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                        .frame(minHeight: 44)
                        .padding(.horizontal, 18)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Ink.sealFill))
                        .contentShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
            if let secondaryActionTitle, let secondaryAction {
                Button(action: secondaryAction) {
                    Text(secondaryActionTitle)
                        .font(.subheadline.bold())
                        .foregroundStyle(Ink.seal)
                        .frame(minHeight: 44)
                        .padding(.horizontal, 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if let linkTitle, let linkAction {
                Button(action: linkAction) {
                    Text(linkTitle)
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                        .underline()
                        .multilineTextAlignment(.center)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
