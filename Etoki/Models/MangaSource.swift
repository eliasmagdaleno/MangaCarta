//
//  MangaSource.swift
//  Etoki
//
//  The source-abstraction seam. Everything the app does to browse and read manga
//  goes through a `MangaSource`, not a concrete API. `LocalSource` is the one built in;
//  installed extension Sources plug in through `ExtensionSource`.
//
//  Designed to be BRIDGE-FRIENDLY: every parameter is an `Int`/`String` and every
//  return value is a value/Codable domain type, with no Swift-only constructs crossing
//  the source boundary. This keeps the door open for a future dynamic-extension runtime
//  (JS/WASM) whose sources could conform to the same contract via a bridge.
//

import Foundation

/// A browsable, readable manga source (MangaDex, and later others).
protocol MangaSource {
    /// Stable identifier persisted in `Manga.sourceId` and `SourceRegistry` (e.g. "mangadex").
    var id: String { get }
    /// Human-readable name for pickers/UI (e.g. "MangaDex").
    var name: String { get }
    /// Whether this source is hidden whole while adult content is off.
    var isNSFW: Bool { get }
    /// The Source declared that some of its titles are adult (`mixed`, `adultOnly`, or a
    /// reader's elevation). Decides how an unrated title is treated (ADR-0022 A6).
    var declaresAdultTitles: Bool { get }
    /// Whether this source publishes external ids (for example MAL ids) that can be
    /// used by cross-catalogue resolution.
    var publishesExternalIds: Bool { get }

    func listingPage(operation: String, query: String, limit: Int, offset: Int) async throws -> MangaListingPage

    /// Search the source by title. Results carry `coverURL` and `sourceId`.
    func search(title: String, limit: Int, offset: Int) async throws -> [Manga]
    /// Whether this source can browse by a genre/tag name (see `mangaByTag`). The detail
    /// screen renders tappable genre chips only when this is true. Optional capability;
    /// defaults to false. Must be a protocol requirement so overrides dispatch through
    /// `any MangaSource` (see the NOTE below).
    var supportsSearch: Bool { get }
    var participatesInExternalMatching: Bool { get }
    /// The one language this Source's chapters are in, as a BCP 47 tag, or `nil` when it cannot be told.
    var readingLanguage: String? { get }
    var admitsUnratedTitlesForDiscovery: Bool { get }
    var supportsTagBrowse: Bool { get }
    /// A genre/tag browse feed matching the given tag display name (as surfaced in
    /// `MangaDetail.tags`). Optional capability. Bridge-friendly: String/Int in, value out.
    func mangaByTag(tag: String, limit: Int, offset: Int) async throws -> [Manga]
    /// A "popular" browse feed (rating-ordered on MangaDex).
    func popular(limit: Int, offset: Int) async throws -> [Manga]
    /// A "newest titles" browse feed (creation-ordered on MangaDex). Optional capability.
    func newTitles(limit: Int, offset: Int) async throws -> [Manga]
    /// A "latest updates" feed (recent chapters → unique manga). Optional capability.
    /// `offset` pages the feed. Note it addresses the source's *underlying* feed, not the
    /// returned manga: MangaDex pages recent chapters and then dedupes them to unique
    /// manga, so a page can return far fewer than `limitTitles` items without being the
    /// end of the feed. Callers must not treat a short page as exhaustion.
    func latestUpdates(limitTitles: Int, offset: Int) async throws -> [MangaUpdate]
    /// Enriched metadata for a single manga.
    func mangaDetail(id: String) async throws -> MangaDetail
    /// Fetch a listing by source id when the source supports id-based lookup.
    func manga(id: String) async throws -> Manga?
    /// The readable chapter list for a manga.
    func chapters(mangaId: String) async throws -> [Chapter]
    /// The per-page image URLs for a chapter.
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL]
    /// Whether this source can list more than one cover for a manga (see `covers`).
    var supportsCovers: Bool { get }
    /// Every cover the source offers for a manga, its current one included, in display order.
    /// Optional capability (ADR-0003 Amendment 19).
    func covers(mangaId: String) async throws -> [MangaCover]
    /// How many page images the reader may prefetch concurrently for this source.
    /// Lower it for rate-limit-sensitive image CDNs. Default 5.
    var imagePrefetchConcurrency: Int { get }
    /// The human-facing web page for a manga on the source's site (for "open in
    /// browser"). Optional capability; nil when the source has no web presence.
    func webURL(forManga id: String) async throws -> URL?

    // NOTE: these three must be protocol requirements (not extension-only) so a
    // source's override is reached through `any MangaSource` — extension-only
    // members dispatch statically and always hit the defaults.

    /// Titles for the three Home browse rails: [popular, latest-updates, new-titles].
    var homeRailTitles: [String] { get }
    /// The Home feeds this source declares. Undeclared feeds have no rail and are not
    /// loaded. Built-in sources use the default, while extension sources derive this
    /// from their declaration's capabilities.
    var homeFeedCapabilities: Set<SourceOperation> { get }
    /// Eyebrow labels above the rail titles, describing how each feed is actually
    /// ordered (e.g. "Top rated"). Empty (the default) hides the eyebrows.
    var homeRailEyebrows: [String] { get }
    /// Whether the middle (latest-updates) rail shows the tinted "NEW" badge.
    var latestRailShowsNewBadge: Bool { get }

    /// Whether this source participates in browse/search surfaces. This must be a
    /// protocol requirement so overrides dispatch through `any MangaSource`.
    var isBrowsable: Bool { get }
    /// Whether refresh, metadata upgrades, and external progress sync may query it.
    var participatesInUpdates: Bool { get }
    /// Source-qualified image authority, or nil. Cover authority is derived below.
    var pageImagePolicy: PageImagePolicy? { get }
    /// Where this Source wants its page-image loads reported, or `nil` for no reports
    /// (ADR-0003 Amendment 9). A value the host computes, not a call across the bridge.
    /// A protocol requirement so an `ExtensionSource` override dispatches through
    /// `any MangaSource`.
    var imageLoadReportTarget: ImageLoadReportTarget? { get }

}

/// Errors common to the source layer (distinct from a source's own transport errors).
enum SourceError: LocalizedError {
    /// No registered source can provide the requested capability yet.
    case unavailable(String)
    /// The source does not implement an optional capability (carries the capability name).
    case unsupported(String)
    /// A Cloudflare interactive challenge was shown but never completed (dismissed/timed out).
    case cloudflareUnsolved
    /// The WebView could not load the page (carries the underlying reason).
    case navigationFailed(String)
    /// The extraction script failed or its output couldn't be decoded (carries the reason).
    case extractionFailed(String)

    var errorDescription: String? {
        switch self {
        case .unavailable(let capability):
            return "No source is available for \(capability)."
        case .unsupported(let capability):
            return "This source doesn't support \(capability)."
        case .cloudflareUnsolved:
            return "Cloudflare verification wasn't completed."
        case .navigationFailed(let reason):
            return "Couldn't load the page: \(reason)"
        case .extractionFailed(let reason):
            return "Couldn't read the page: \(reason)"
        }
    }
}

// MARK: - Optional capabilities

/// Default implementations for feed methods a source may not offer. A source that lacks
/// a "new titles" or "latest updates" feed simply doesn't implement these and callers get
/// a clear `SourceError.unsupported` instead of a crash. MangaDex overrides all of them.
extension MangaSource {
    var supportsSearch: Bool { true }
    var participatesInExternalMatching: Bool { participatesInUpdates }
    var readingLanguage: String? { nil }
    var admitsUnratedTitlesForDiscovery: Bool { false }
    var isBrowsable: Bool { true }
    var participatesInUpdates: Bool { true }
    var pageImagePolicy: PageImagePolicy? { nil }
    /// Derived authority for covers: server identity is retained; an Extension Referer
    /// requires explicit cover opt-in (ADR-0003 Amendment 16).
    var coverImagePolicy: PageImagePolicy? { pageImagePolicy?.coverPolicy }
    var imageLoadReportTarget: ImageLoadReportTarget? { nil }
    var isNSFW: Bool { false }
    var declaresAdultTitles: Bool { false }
    var publishesExternalIds: Bool { false }

    func manga(id: String) async throws -> Manga? { nil }

    var supportsTagBrowse: Bool { false }

    func mangaByTag(tag: String, limit: Int, offset: Int) async throws -> [Manga] {
        throw SourceError.unsupported("mangaByTag")
    }

    var supportsCovers: Bool { false }

    func covers(mangaId: String) async throws -> [MangaCover] {
        throw SourceError.unsupported("covers")
    }

    func newTitles(limit: Int, offset: Int) async throws -> [Manga] {
        throw SourceError.unsupported("newTitles")
    }

    func latestUpdates(limitTitles: Int, offset: Int) async throws -> [MangaUpdate] {
        throw SourceError.unsupported("latestUpdates")
    }

    /// First page of the latest-updates feed. Convenience for the many callers that only
    /// ever want the top of the feed (Home rails, tests).
    func latestUpdates(limitTitles: Int) async throws -> [MangaUpdate] {
        try await latestUpdates(limitTitles: limitTitles, offset: 0)
    }

    var imagePrefetchConcurrency: Int { 5 }

    func webURL(forManga id: String) async throws -> URL? { nil }

    var homeRailTitles: [String] { ["Popular", "Recently Updated", "Newly Added"] }
    var homeFeedCapabilities: Set<SourceOperation> { Set(SourceOperation.discoveryFeeds) }
    var homeRailEyebrows: [String] { [] }
    /// Whether the middle (latest-updates) rail shows the tinted "NEW" badge.
    var latestRailShowsNewBadge: Bool { true }
}

/// Listing progress is measured before filtering. No state crosses loads.
struct MangaListingPage: Codable {
    static let ratingNotice = "Some titles are hidden because their age ratings couldn't be checked."
    let items: [Manga]
    let consumed: Int
    let hasMore: Bool
    var unreadableRatings = false
    var skipsHiddenPages = false
    var hiddenTitlesSkipped = false
    var offersContinuation: Bool { unreadableRatings || (hiddenTitlesSkipped && hasMore) }
}

extension MangaSource {
    func listingPage(operation: String, query: String, limit: Int, offset: Int) async throws -> MangaListingPage {
        let items: [Manga]
        switch operation {
        case "search": items = try await search(title: query, limit: limit, offset: offset)
        case "newTitles": items = try await newTitles(limit: limit, offset: offset)
        default: throw SourceError.unsupported(operation)
        }
        return MangaListingPage(items: items, consumed: limit, hasMore: !items.isEmpty)
    }
}

extension MangaSource {
    /// A bounded first window for non-paged discovery surfaces.
    func listingWindow(operation: String, query: String, limit: Int, offset: Int) async throws -> MangaListingPage {
        var consumed = 0
        var hiddenTitlesSkipped = false
        for skipped in 0..<10 {
            if skipped > 0 { try Task.checkCancellation() }
            let page = try await listingPage(operation: operation, query: query, limit: limit, offset: offset + consumed)
            consumed += page.consumed
            hiddenTitlesSkipped = hiddenTitlesSkipped || page.hiddenTitlesSkipped
            if !page.skipsHiddenPages || !page.items.isEmpty || !page.hasMore || page.unreadableRatings
                || page.consumed == 0 || skipped == 9 {
                return MangaListingPage(items: page.items, consumed: consumed, hasMore: page.hasMore,
                                        unreadableRatings: page.unreadableRatings, skipsHiddenPages: page.skipsHiddenPages,
                                        hiddenTitlesSkipped: hiddenTitlesSkipped)
            }
        }
        throw CancellationError()
    }
}
