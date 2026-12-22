//
//  PagedMangaLoader.swift
//  Etoki
//
//  A reusable infinite-scroll pager over any `(limit, offset) -> [Manga]` fetch —
//  the state machine behind Search results and genre browsing. Follows
//  `HomeViewModel`'s conventions: superseded loads are cancelled, stale tasks
//  never write, and cancellation is not surfaced as an error.
//

import Foundation

@MainActor
final class PagedMangaLoader: ObservableObject {
    @Published private(set) var items: [Manga] = []
    /// First-page fetch in flight (grid empty or being replaced).
    @Published private(set) var isLoading = false
    /// Follow-up page fetch in flight (append at the bottom).
    @Published private(set) var isLoadingMore = false
    @Published private(set) var hasMore = false
    @Published var errorMessage: String? = nil

    @Published private(set) var unreadableRatings = false
    @Published private(set) var needsContinuation = false

    @Published private(set) var initialItems: [Manga]
    private var categorySetting: Bool?

    let pageSize: Int

    private var offset = 0
    /// IDs already in `items`. Sources whose ordering shifts between requests
    /// (popularity-ordered feeds, for instance) can repeat entries across pages;
    /// duplicate `Identifiable` ids would break `ForEach`.
    private var seenIDs: Set<String> = []
    private var fetchPage: ((_ limit: Int, _ offset: Int) async throws -> MangaListingPage)?
    private var loadTask: Task<Void, Never>?
    /// Bumped by every `load`/`reset`; a fetch may only write while its
    /// generation is still current.
    private var generation = 0

    init(pageSize: Int = 24, initialItems: [Manga] = []) {
        self.initialItems = initialItems
        self.pageSize = pageSize
    }

    func loadCategory(showAdult: Bool, fetch: @escaping (Int, Int) async throws -> MangaListingPage) {
        guard categorySetting != showAdult else { return }
        if categorySetting != nil { initialItems = [] }
        categorySetting = showAdult
        loadPages(fetch: fetch)
    }

    /// Replace the feed: cancel any in-flight fetch, clear state, load page one.
    func load(fetch: @escaping (_ limit: Int, _ offset: Int) async throws -> [Manga]) {
        loadPages { limit, offset in
            let items = try await fetch(limit, offset)
            return MangaListingPage(items: items, consumed: limit, hasMore: !items.isEmpty)
        }
    }

    func loadPages(fetch: @escaping (_ limit: Int, _ offset: Int) async throws -> MangaListingPage) {
        generation += 1
        let gen = generation
        loadTask?.cancel()
        fetchPage = fetch
        items = []
        seenIDs = []
        offset = 0
        hasMore = false
        errorMessage = nil
        unreadableRatings = false
        needsContinuation = false
        isLoading = true
        isLoadingMore = false
        loadTask = Task { await fetchNext(gen: gen) }
    }

    /// Append the next page when `item` is near the tail of the grid
    /// (within the last three rows of a 3-up grid).
    func loadMoreIfNeeded(current item: Manga) {
        guard hasMore, !isLoading, !isLoadingMore else { return }
        guard items.suffix(9).contains(where: { $0.id == item.id }) else { return }
        let gen = generation
        isLoadingMore = true
        loadTask = Task { await fetchNext(gen: gen) }
    }

    /// Re-attempt the page that just failed, resuming at the current `offset` rather
    /// than restarting the feed — so a transient error mid-scroll doesn't discard
    /// everything already loaded. Deliberately does NOT bump `generation`.
    func retry() {
        guard fetchPage != nil, !isLoading, !isLoadingMore else { return }
        errorMessage = nil
        if items.isEmpty { isLoading = true } else { isLoadingMore = true }
        let gen = generation
        loadTask = Task { await fetchNext(gen: gen) }
    }

    /// Clear everything (e.g. the search query became empty).
    func reset() {
        generation += 1
        loadTask?.cancel()
        fetchPage = nil
        unreadableRatings = false
        needsContinuation = false
        items = []
        seenIDs = []
        offset = 0
        hasMore = false
        errorMessage = nil
        isLoading = false
        isLoadingMore = false
    }

    private func fetchNext(gen: Int) async {
        guard let fetch = fetchPage else { return }
        needsContinuation = false
        do {
            for skipped in 0..<10 {
                try Task.checkCancellation()
                let page = try await fetch(pageSize, offset)
                guard gen == generation, !Task.isCancelled else { return }
                let fresh = page.items.filter { seenIDs.insert($0.id).inserted }
                items.append(contentsOf: fresh)
                offset += page.consumed
                unreadableRatings = unreadableRatings || page.unreadableRatings
                hasMore = page.hasMore && (page.skipsHiddenPages || !fresh.isEmpty)
                needsContinuation = page.skipsHiddenPages && page.items.isEmpty && hasMore
                guard page.skipsHiddenPages, page.items.isEmpty, hasMore,
                      !page.unreadableRatings, page.consumed > 0, skipped < 9 else { break }
            }
        } catch is CancellationError {
            return
        } catch {
            guard gen == generation, !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
        if gen == generation {
            isLoading = false
            isLoadingMore = false
        }
    }
}
