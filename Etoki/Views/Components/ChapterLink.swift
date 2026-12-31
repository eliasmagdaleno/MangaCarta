import SwiftUI

/// A chapter that opens the reader, with its menu and matching accessibility actions. The title
/// page and the full list both use it, so a change to what a chapter offers is made once.
struct ChapterLink: View {
    let chapter: Chapter
    let manga: Manga
    /// Every chapter of the title, not only the ones on screen.
    let chapters: [Chapter]
    /// The order on screen, which decides what "below" means.
    let descending: Bool
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var downloads: DownloadCenter
    @Environment(\.imageCache) private var imageCache

    var body: some View {
        let isRead = history.isRead(chapter, in: manga)
        let readAction = isRead ? "Mark as unread" : "Mark as read"
        NavigationLink {
            // The row advertises a saved position (ChapterRow's resume marker),
            // so tapping it has to honour one — ADR-0014 decision 11.
            if let source = downloads.readerSource(for: manga) {
                ReaderView(manga: manga, chapter: chapter,
                           source: source,
                           imageCache: imageCache,
                           initialPosition: history.entry(for: chapter, in: manga)?.position,
                           chapters: chapters)
            } else {
                UnavailableSourceView()
            }
        } label: {
            ChapterRow(chapter: chapter, manga: manga)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button { toggleRead() } label: {
                Label(readAction, systemImage: isRead ? "circle" : "checkmark.circle")
            }
            Button { markAllBelow() } label: {
                Label("Mark all below as read", systemImage: "arrow.down.to.line")
            }
            ChapterDownloadButtons(chapter: chapter, manga: manga, chapters: chapters)
        }
        .downloadAccessibilityAction(for: chapter, of: manga, in: chapters, with: downloads)
        .accessibilityAction(named: readAction) { toggleRead() }
        .accessibilityAction(named: "Mark this and all below as read") { markAllBelow() }
    }

    private func toggleRead() { history.toggleRead(manga: manga, chapter: chapter) }

    private func markAllBelow() {
        history.markRead(manga: manga, chapters: chaptersFrom(chapter, downIn: chapters, descending: descending))
    }
}
