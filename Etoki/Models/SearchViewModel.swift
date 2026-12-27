//
//  SearchViewModel.swift
//  Etoki
//
//  Drives the Search tab: a debounced, source-scoped title search whose results
//  page through a shared `PagedMangaLoader`. Source resolution mirrors
//  `HomeViewModel` (read-time via the registry) so switching the searched source
//  re-sources results without recreating the view model.
//

import Foundation

@MainActor
final class SearchViewModel: ObservableObject {
    /// Owns results / pagination / loading state; the view observes it directly.
    let loader: PagedMangaLoader

    /// Results when every Source is searched at once.
    let all = AllSourcesSearch()
    /// Search every visible Source instead of the one in `source`.
    @Published private(set) var searchesAll = false

    /// The source to search; nil follows the registry's active source.
    @Published var selectedSourceID: String? = nil
    /// True once a non-empty query has been submitted — distinguishes the idle
    /// prompt from a genuine "no results".
    @Published private(set) var hasSearched = false
    /// Changes each time the results are cleared or replaced, so the screen can return to the top.
    /// Without that it keeps the old list's scroll position, far below the new content.
    @Published private(set) var resultsID = 0
    var searchStarted: (() -> Void)?
    /// Whether adult Sources may be searched, read each time so the switch applies at once.
    var includesAdult: () -> Bool = { UserDefaults.standard.bool(forKey: RepositorySettingsViewModel.showAdultSourcesKey) }

    /// Where `source` comes from. Mirrors `HomeViewModel.SourceBinding`, and for the same
    /// reason: a singleton fallback is silently wrong whenever the graph was built with an
    /// injected registry.
    private enum SourceBinding {
        /// A fixed source, injected by a test.
        case fixed(MangaSource)
        /// The graph's registry, read at access time.
        case registry(SourceRegistry)
    }

    private let binding: SourceBinding
    private let debounce: Duration
    private var debounceTask: Task<Void, Never>?
    private var lastQuery = ""

    /// A fixed source. Tests use this; nothing in the app does.
    convenience init(source: MangaSource,
                     debounce: Duration = .milliseconds(350),
                     pageSize: Int = 24) {
        self.init(binding: .fixed(source), debounce: debounce, pageSize: pageSize)
    }

    /// The graph's registry, handed over from the environment by `SearchView`. See
    /// `HomeViewModel.init(registry:)` for why the singleton is not an acceptable default.
    convenience init(registry: SourceRegistry,
                     debounce: Duration = .milliseconds(350),
                     pageSize: Int = 24) {
        self.init(binding: .registry(registry), debounce: debounce, pageSize: pageSize)
    }

    private init(binding: SourceBinding, debounce: Duration, pageSize: Int) {
        self.binding = binding
        self.debounce = debounce
        self.loader = PagedMangaLoader(pageSize: pageSize)
    }

    /// The source these results come from — resolved at read time so a chip switch
    /// or a Settings source change is reflected on the next search.
    var source: MangaSource? {
        switch binding {
        case .fixed(let source):
            return source
        case .registry(let registry):
            return selectedSourceID.flatMap { registry.source(id: $0) } ?? registry.active
        }
    }

    /// Called on every keystroke from `.searchable`. Debounces, then searches.
    func queryChanged(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        lastQuery = trimmed
        debounceTask?.cancel()

        guard !trimmed.isEmpty else {
            hasSearched = false
            resultsID += 1
            loader.reset()
            all.reset()
            return
        }

        debounceTask = Task { [debounce] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
            self.runSearch(trimmed)
        }
    }

    /// Switch the searched source and immediately re-run the current query.
    func selectSource(id: String) {
        guard id != selectedSourceID || searchesAll else { return }
        searchesAll = false
        all.reset()
        selectedSourceID = id
        rerun()
    }

    func selectAll() {
        guard !searchesAll else { return }
        searchesAll = true
        rerun()
    }

    private func rerun() {
        debounceTask?.cancel()
        if lastQuery.isEmpty {
            resultsID += 1
            loader.reset()
            hasSearched = false
        } else {
            runSearch(lastQuery)
        }
    }

    /// The adult switch changed. The query re-runs exactly once either way — a `mixed`
    /// Source filters its titles by the switch — after falling back to `fallbackID` if the
    /// searched Source was just hidden. `selectSource` already re-runs, so it is never
    /// followed by `retry`; it is skipped when it would be a no-op.
    func adultContentChanged(searchedSourceIsVisible: Bool, fallbackID: String) {
        if !searchesAll, !searchedSourceIsVisible, fallbackID != selectedSourceID {
            selectSource(id: fallbackID)
        } else {
            retry()
        }
    }

    /// Re-run the last query (e.g. after an error).
    func retry() {
        guard !lastQuery.isEmpty else { return }
        runSearch(lastQuery)
    }

    /// The Sources "All" searches, and so whether offering it makes sense.
    var searchableSources: [any MangaSource] {
        switch binding {
        case .fixed(let source): return [source]
        case .registry(let registry): return registry.visibleSources(includeAdult: includesAdult()).filter(\.supportsSearch)
        }
    }

    private func runSearch(_ query: String) {
        resultsID += 1
        if searchesAll {
            loader.reset()
            markSearched()
            all.search(query, in: searchableSources)
            return
        }
        guard source?.supportsSearch == true else {
            hasSearched = false
            loader.reset()
            return
        }
        markSearched()
        // Capture the source as a value so the escaping fetch closure doesn't
        // reach back into main-actor state, and so a later source switch can't
        // change which source this in-flight page belongs to.
        guard let source = self.source else { return }
        loader.loadPages { limit, offset in
            try await source.listingPage(operation: "search", query: query, limit: limit, offset: offset)
        }
    }

    private func markSearched() {
        let wasSearched = hasSearched
        hasSearched = true
        if !wasSearched { searchStarted?() }
    }
}
