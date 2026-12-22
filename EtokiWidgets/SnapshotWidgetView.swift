import SwiftUI
import WidgetKit

struct SnapshotWidgetView: View {
    let entry: SnapshotEntry
    let kind: WidgetKind
    @Environment(\.widgetFamily) private var family
    @Environment(\.dynamicTypeSize) private var typeSize

    private var rows: [WidgetWorkRow] {
        let rows = kind == .reading ? entry.snapshot?.continueReading : entry.snapshot?.newChapters
        return Array((rows ?? []).prefix(family == .systemSmall ? 1 : typeSize.isAccessibilitySize ? 2 : 3))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(kind.title)
                .font(.system(.caption, design: .serif).bold())
                .foregroundStyle(Ink.secondary)
            if rows.isEmpty {
                Text(kind.empty)
                    .font(.system(.subheadline, design: .serif).weight(.semibold))
                    .foregroundStyle(Ink.primary)
                    .frame(maxHeight: .infinity, alignment: .leading)
            } else {
                ForEach(rows) { row in
                    if family == .systemSmall {
                        widgetRow(row)
                    } else {
                        Link(destination: WidgetRowPresentation(row: row, kind: kind).link) { widgetRow(row) }
                    }
                }
                if kind == .reading {
                    Rectangle().fill(Ink.seal).frame(height: 1)
                } else if let total = entry.snapshot?.newChaptersTotal, total > 0 {
                    Text(family == .systemSmall ? (total > 1 ? WidgetRowPresentation.more(total: total) : "")
                         : WidgetRowPresentation.footer(total: total))
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(Ink.seal)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(Ink.background, for: .widget)
        .widgetURL(family == .systemSmall ? rows.first.map { WidgetRowPresentation(row: $0, kind: kind).link }
                   ?? WidgetDeepLink.library.url : WidgetDeepLink.library.url)
        .accessibilityHint(WidgetRowPresentation.hint)
        .redacted(reason: entry.placeholder ? .placeholder : [])
    }

    private func widgetRow(_ row: WidgetWorkRow) -> some View {
        let presentation = WidgetRowPresentation(row: row, kind: kind)
        return HStack(alignment: .center, spacing: 8) {
            WidgetCover(row: row, directory: entry.directory)
                .frame(width: family == .systemSmall ? 44 : 28, height: family == .systemSmall ? 66 : 40)
                .clipShape(.rect(cornerRadius: 8))
                .privacySensitive()
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(presentation.title)
                    .font(.system(.caption, design: .serif).bold())
                    .lineLimit(2)
                    .layoutPriority(1)
                    .foregroundStyle(Ink.primary)
                    .widgetAccentable()
                    .privacySensitive()
                if !row.isRedacted {
                    Text(presentation.metadata)
                        .font(.system(.caption2, design: .monospaced))
                        .lineLimit(1)
                        .foregroundStyle(Ink.secondary)
                    ViewThatFits(in: .vertical) {
                        Text(row.date, style: .relative).font(.caption2).foregroundStyle(Ink.tertiary)
                        EmptyView()
                    }
                    .accessibilityHidden(true)
                    .layoutPriority(-1)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(presentation.label)
        .accessibilityHint(WidgetRowPresentation.hint)
    }
}

private struct WidgetCover: View {
    let row: WidgetWorkRow
    let directory: URL?

    var body: some View {
        if !row.isRedacted,
           let url = WidgetSnapshotReader(directory: directory).coverURL(row.coverFile),
           let image = UIImage(contentsOfFile: url.path) {
            if #available(iOS 18.0, *) {
                Image(uiImage: image).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill()
            } else {
                Image(uiImage: image).resizable().scaledToFill()
            }
        } else {
            Rectangle().fill(Ink.surfaceAlt)
                .overlay { Image(systemName: "book.closed").foregroundStyle(Ink.tertiary) }
        }
    }
}
