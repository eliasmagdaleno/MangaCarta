import SwiftUI
import WidgetKit

struct SnapshotWidgetView: View {
    let entry: SnapshotEntry
    let kind: WidgetKind
    @Environment(\.widgetFamily) private var family
    @Environment(\.dynamicTypeSize) private var typeSize

    private var isSmall: Bool { family == .systemSmall }

    private var rows: [WidgetWorkRow] {
        let rows = kind == .reading ? entry.snapshot?.continueReading : entry.snapshot?.newChapters
        return Array((rows ?? []).prefix(isSmall ? 1 : typeSize.isAccessibilitySize ? 2 : 3))
    }

    var body: some View {
        Group {
            if rows.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    heading
                    Text(kind.empty)
                        .font(.system(.subheadline, design: .serif).weight(.semibold))
                        .foregroundStyle(Ink.primary)
                        .frame(maxHeight: .infinity, alignment: .leading)
                }
            } else if isSmall {
                content(rows)
            } else {
                // Shorter phones and larger text show fewer rows; the heading and footer never clip.
                ViewThatFits(in: .vertical) {
                    content(rows)
                    content(Array(rows.prefix(2)))
                    content(Array(rows.prefix(1)))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(Ink.background, for: .widget)
        .widgetURL(isSmall ? rows.first.map { WidgetRowPresentation(row: $0, kind: kind).link }
                   ?? WidgetDeepLink.library.url : WidgetDeepLink.library.url)
        .accessibilityHint(WidgetRowPresentation.hint)
        .redacted(reason: entry.placeholder ? .placeholder : [])
    }

    private var heading: some View {
        Text(kind.title)
            .font(.system(.caption, design: .serif).bold())
            .lineLimit(1)
            .foregroundStyle(Ink.secondary)
    }

    private func content(_ rows: [WidgetWorkRow]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            heading
            ForEach(rows) { row in
                if isSmall {
                    smallRow(row)
                } else {
                    Link(destination: WidgetRowPresentation(row: row, kind: kind).link) { mediumRow(row) }
                }
            }
            if kind == .reading {
                Rectangle().fill(Ink.seal).frame(height: 1)
            } else if let total = entry.snapshot?.newChaptersTotal, total > (isSmall ? 1 : 0) {
                Text(isSmall ? WidgetRowPresentation.more(total: total) : WidgetRowPresentation.footer(total: total))
                    .font(.system(.caption2, design: .monospaced))
                    .lineLimit(1)
                    .foregroundStyle(Ink.seal)
            }
        }
    }

    private func smallRow(_ row: WidgetWorkRow) -> some View {
        let presentation = WidgetRowPresentation(row: row, kind: kind)
        return HStack(alignment: .center, spacing: 8) {
            cover(row, width: 44, height: 66)
            ViewThatFits(in: .vertical) {
                smallText(row, presentation, showsDate: true)
                smallText(row, presentation, showsDate: false)
            }
            Spacer(minLength: 0)
        }
        .modifier(RowAccessibility(label: presentation.label))
    }

    private func smallText(_ row: WidgetWorkRow, _ presentation: WidgetRowPresentation,
                           showsDate: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            title(presentation).lineLimit(row.isRedacted ? 4 : 2)
            if !row.isRedacted {
                metadata(presentation.shortMetadata).lineLimit(2)
                if showsDate { date(row).minimumScaleFactor(0.8) }
            }
        }
    }

    private func mediumRow(_ row: WidgetWorkRow) -> some View {
        let presentation = WidgetRowPresentation(row: row, kind: kind)
        return HStack(alignment: .center, spacing: 8) {
            cover(row, width: 20, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                title(presentation).lineLimit(1)
                if !row.isRedacted {
                    // A relative date claims all the width it is offered, so it takes what
                    // progress leaves; ViewThatFits always judged it too wide and dropped it.
                    HStack(spacing: 8) {
                        metadata(presentation.metadata).layoutPriority(1)
                        date(row)
                    }
                    .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .modifier(RowAccessibility(label: presentation.label))
    }

    private func title(_ presentation: WidgetRowPresentation) -> some View {
        Text(presentation.title)
            .font(.system(.caption, design: .serif).bold())
            .foregroundStyle(Ink.primary)
            .widgetAccentable()
            .privacySensitive()
    }

    private func metadata(_ text: String) -> some View {
        Text(text).font(.system(.caption2, design: .monospaced)).foregroundStyle(Ink.secondary)
    }

    private func date(_ row: WidgetWorkRow) -> some View {
        Text(row.date, style: .relative).font(.caption2).lineLimit(1).foregroundStyle(Ink.tertiary)
    }

    private func cover(_ row: WidgetWorkRow, width: CGFloat, height: CGFloat) -> some View {
        WidgetCover(row: row, directory: entry.directory)
            .frame(width: width, height: height)
            .clipShape(.rect(cornerRadius: isSmall ? 8 : 4))
            .privacySensitive()
            .accessibilityHidden(true)
    }
}

private struct RowAccessibility: ViewModifier {
    let label: String

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityHint(WidgetRowPresentation.hint)
    }
}

private struct WidgetCover: View {
    let row: WidgetWorkRow
    let directory: URL?
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        if let image = WidgetSnapshotReader(directory: directory).coverImage(for: row) {
            if #available(iOS 18.0, *) {
                Image(uiImage: image).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill()
            } else {
                Image(uiImage: image).resizable().scaledToFill()
            }
        } else {
            // Tinted and StandBy modes keep only opacity, so an opaque fill would hide the book.
            Rectangle().fill(renderingMode == .fullColor ? Ink.surfaceAlt : Ink.surfaceAlt.opacity(0.2))
                .overlay { Image(systemName: "book.closed").foregroundStyle(Ink.tertiary) }
        }
    }
}
