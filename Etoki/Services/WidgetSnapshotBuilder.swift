import Foundation
import CryptoKit

/// One image a Work's widget row could show. A Work can have two, best first.
struct WidgetCoverRequest {
    let workID: UUID
    let url: URL
    let pagePolicy: PageImagePolicy?
    let fileName: String
}

@MainActor
struct WidgetSnapshotBuilder {
    let works: WorkStore
    let library: LibraryStore
    let history: HistoryStore
    let updates: UpdateStateStore
    let registry: SourceRegistry
    let coverChoices: CoverChoiceStore
    let defaults: UserDefaults
    /// Transient evidence only; saved state currently has no displayed Listing rating.
    var displayedRating: (ListingKey) -> String? = { _ in nil }

    func build(now: Date) -> (snapshot: WidgetSnapshot, covers: [WidgetCoverRequest]) {
        let summaries = LibraryUpdatesPresentation.summaries(works: works, library: library, history: history,
                                                            updates: updates, registry: registry, now: now)
        var covers: [WidgetCoverRequest] = []
        let recent = summaries.compactMap { summary -> (WorkUpdateSummary, ReadingEntry)? in
            guard let work = works.work(summary.id), let entry = history.entries.first(where: { entry in
                work.listings.contains { $0.mangaId == entry.mangaId && (entry.sourceId == nil || $0.sourceId == entry.sourceId) }
            }) else { return nil }
            return (summary, entry)
        }.sorted {
            if $0.1.updatedAt != $1.1.updatedAt { return $0.1.updatedAt > $1.1.updatedAt }
            return $0.0.id.raw.uuidString < $1.0.id.raw.uuidString
        }
        let reading = recent.prefix(4).map { summary, entry in
            let item = library.items.first { $0.id == summary.displayManga.id && ($0.sourceId ?? LegacySourceID.unattributed) == summary.displayManga.sourceId }
            let unread = item.map { history.unreadCount(for: $0) } ?? 0
            let progress: WidgetWorkRow.Progress = entry.isComplete
                ? .finishedChapter(chapter: entry.chapterNumber, unread: unread)
                : .inChapter(chapter: entry.chapterNumber, page: entry.page + 1, pageCount: entry.pageCount)
            return row(summary, date: entry.updatedAt, progress: progress, count: 0, covers: &covers)
        }
        let discoveries = summaries.filter { $0.newlyDiscoveredCount > 0 && !$0.isMuted }.sorted {
            if $0.newestDiscoveryAt != $1.newestDiscoveryAt {
                return ($0.newestDiscoveryAt ?? .distantPast) > ($1.newestDiscoveryAt ?? .distantPast)
            }
            return $0.id.raw.uuidString < $1.id.raw.uuidString
        }
        let newRows = discoveries.prefix(4).map {
            row($0, date: $0.newestDiscoveryAt ?? .distantPast, progress: nil, count: $0.newlyDiscoveredCount, covers: &covers)
        }
        return (WidgetSnapshot(version: 1, generatedAt: now, continueReading: reading,
                               newChapters: newRows, newChaptersTotal: discoveries.count), covers)
    }

    private func row(_ summary: WorkUpdateSummary, date: Date, progress: WidgetWorkRow.Progress?, count: Int,
                     covers: inout [WidgetCoverRequest]) -> WidgetWorkRow {
        let hidden = works.work(summary.id).map { hidesDetails(for: $0, displayed: ListingKey(summary.displayManga)) } ?? true
        if !hidden {
            let displayed = summary.displayManga
            for candidate in coverChoices.candidates(for: ListingKey(displayed), ownURL: displayed.coverURL) {
                let hash = SHA256.hash(data: Data(candidate.url.absoluteString.utf8))
                    .prefix(6).map { String(format: "%02x", $0) }.joined()
                covers.append(WidgetCoverRequest(workID: summary.id.raw, url: candidate.url,
                                                 pagePolicy: candidate.pagePolicy,
                                                 fileName: "\(summary.id.raw.uuidString)-\(hash).jpg"))
            }
        }
        return WidgetWorkRow(workId: summary.id.raw, title: hidden ? nil : works.work(summary.id)?.displayTitle,
                             isRedacted: hidden, progress: hidden ? nil : progress, newChapterCount: count,
                             date: date, coverFile: nil)
    }

    private func hidesDetails(for work: Work, displayed: ListingKey) -> Bool {
        guard !defaults.bool(forKey: AdultContentSetting.key) else { return false }
        if AdultSurfacePrivacy.hidesDetails(for: work, registry: registry, defaults: defaults) { return true }
        if work.listings.contains(where: { registry.source(id: $0.sourceId) == nil }) { return true }
        guard let rating = displayedRating(displayed) else { return hidesUnknownRating }
        return AdultContentFilter.adultRatings.contains(rating)
    }

    /// Owner decision, 2026-12-21: a registered none Source vouches for unrated titles.
    private var hidesUnknownRating: Bool { false }
}
