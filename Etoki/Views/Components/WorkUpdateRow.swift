import SwiftUI

struct WorkUpdateRow: View {
    @EnvironmentObject private var registry: SourceRegistry
    @EnvironmentObject private var updates: UpdateStateStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let summary: WorkUpdateSummary

    var body: some View {
        NavigationLink {
            MangaDetailView(manga: summary.displayManga, registry: registry)
        } label: {
            HStack(spacing: Gutter.rail) {
                CachedAsyncImage(url: summary.displayManga.coverURL,
                                 pagePolicy: registry.coverImagePolicy(for: summary.displayManga.sourceId)) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        CoverPlaceholder()
                    }
                }
                .frame(width: 44, height: 63)
                .clipShape(.rect(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Ink.hairline, lineWidth: 1))

                // The count moves under the title at the largest text sizes.
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                    : AnyLayout(HStackLayout(spacing: Gutter.rail))
                layout {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(summary.displayManga.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Ink.primary)
                            .lineLimit(2)
                        Text(summary.newestChapterText ?? summary.unreadChapterText)
                            .font(.footnote)
                            .foregroundStyle(Ink.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if summary.newlyDiscoveredCount > 0 {
                        Text("\(summary.newlyDiscoveredCount) new")
                            .font(.inkMeta(12, weight: .semibold))
                            .foregroundStyle(Ink.seal)
                            .fixedSize()
                    }
                }
            }
            .padding(.vertical, 10)
            .overlay(alignment: .bottom) { Rectangle().fill(Ink.hairline).frame(height: 1) }
            .contentShape(.rect)
            // On the link's *content*: the link's button takes its label from here. Applied to
            // the link itself, as it was, the button still read its children ("…, 2 new"), so
            // "Muted" and the new-chapter count were never spoken (found by
            // AccessibilityAuditUITests.testNotificationMuteControlsAreAccessible).
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(summary.accessibilityLabel)
        }
        .buttonStyle(.plain)
        // The row is one element, so the menu's item is also offered as a named action.
        .accessibilityAction(named: muteTitle) {
            updates.setMuted(!isMuted, workId: summary.id)
        }
        .contextMenu {
            Button {
                updates.setMuted(!isMuted, workId: summary.id)
            } label: {
                Label(muteTitle, systemImage: isMuted ? "bell" : "bell.slash")
            }
            .accessibilityIdentifier("workMuteToggle")
        }
    }

    private var isMuted: Bool { summary.isMuted }
    private var muteTitle: String { isMuted ? "Unmute notifications" : "Mute notifications" }
}
