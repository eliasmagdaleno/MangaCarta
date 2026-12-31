//
//  MangaDetailViewModel.swift
//  Etoki
//
//  Created by Elias Magdaleno on 11/13/25.
//

import Foundation
@MainActor
final class MangaDetailViewModel: ObservableObject {

    let manga: Manga

    /// The source currently being fulfilled from. Starts as this manga's own source and
    /// moves when the reader picks another (ADR-0004); injectable for tests.
    ///
    /// Optional because `init` runs before the environment exists, so a view cannot hand
    /// over the graph's registry there. It used to reach `SourceRegistry.shared` instead,
    /// which is right in production and wrong whenever the graph was built with an injected
    /// registry — the failure was a detail page that could not load its chapters. `adopt`
    /// fills it in on appear; until then this page has no source and says so.
    private var source: MangaSource?

    /// Which Listing chapters are being loaded from. Distinct from `manga`, which stays put:
    /// ADR-0001 makes the **Work** the manga and a Listing only one source's copy of it, so
    /// switching source changes where chapters come from, not what the reader is looking at.
    @Published private(set) var activeListing: ListingKey

    /// Manga identity paired with the active fulfillment so reader requests and history
    /// name the Listing that supplied the chapter, without changing the displayed Work.
    var readerManga: Manga {
        activeListing == ListingKey(manga) ? manga : manga.relisted(as: activeListing)
    }

    /// The chapter list came from the title's downloads because its Source could not answer.
    @Published private(set) var isShowingSavedChapters = false
    private var savedChapters: (ListingKey) -> [Chapter] = { _ in [] }

    private var loadGeneration = 0

    @Published var authors: [String] = []
    @Published var description: String = ""
    @Published var tags: [String] = []
    @Published var detailTags: [Tag] = []
    @Published var contentRating: String? = nil
    /// Nil until the Source answers, and when it does not say. A title opened from the Library or
    /// History carries neither.
    @Published private(set) var status: String?
    @Published private(set) var year: Int?
    /// The active Listing's Source hint for how this title reads (ADR-0003 Amendment 12).
    @Published var readingModeHint: ReadingMode? = nil
    @Published var chapters: [Chapter] = []
    @Published var isLoading = false
    @Published var errorMessage: String? = nil

    init(manga: Manga, source: MangaSource? = nil) {
        self.manga = manga
        self.source = source
        self.activeListing = ListingKey(manga)
    }

    /// Binds this page to the graph's registry — the one the view reads from the
    /// environment, which `init` could not see. Called on every appear, so it re-resolves
    /// whichever Listing is active rather than snapping back to the one the page opened
    /// with; an active Listing whose source was uninstalled remains unavailable.
    func adopt(registry: SourceRegistry, savedChapters: @escaping (ListingKey) -> [Chapter] = { _ in [] }) {
        self.savedChapters = savedChapters
        source = registry.source(id: activeListing.sourceId)
            ?? (activeListing.sourceId == manga.sourceId ? registry.source(for: manga) : nil)
    }

    /// Points this page at another of the Work's Listings. The caller reloads.
    ///
    /// An unregistered source is **refused rather than half-applied**: pointing the page at
    /// a source it cannot reach would empty the chapter list, which reads as the manga
    /// having no chapters rather than as the source being unavailable.
    func retarget(to listing: ListingKey, using registry: SourceRegistry) {
        guard let source = registry.source(id: listing.sourceId) else { return }
        self.source = source
        self.activeListing = listing
        loadGeneration += 1
    }

    /// Uses the list kept with the downloads. The whole list, so a chapter that is not saved is still
    /// named instead of being skipped.
    private func showSavedChapters(of listing: ListingKey) -> Bool {
        let saved = savedChapters(listing)
        guard !saved.isEmpty else { return false }
        isShowingSavedChapters = true
        chapters = saved
        return true
    }

    static func emptyChaptersText(source: MangaSource?, isLoading: Bool, hasChapters: Bool,
                                  storedLanguage: String? = nil) -> String? {
        guard !isLoading, !hasChapters else { return nil }
        guard let extensionSource = source as? ExtensionSource else { return "No chapters yet." }
        return emptyChaptersText(policy: extensionSource.declaration.languages,
                                 storedLanguage: storedLanguage ?? SourceLanguageSetting.stored(
                                    for: extensionSource.declaration.qualifiedId.rawValue))
    }

    static func emptyChaptersText(policy: LanguagePolicy, storedLanguage: String?) -> String {
        guard policy.mode != .fixed,
              let language = SourceLanguageSetting.effective(policy: policy, stored: storedLanguage) else {
            return "No chapters yet."
        }
        return "No chapters in \(SourceLanguageSetting.displayName(for: language))."
    }

    func load() {
        Task {
            await loadAsync()
        }
    }

    /// Internal (not private) so tests can await it deterministically instead of racing
    /// the fire-and-forget `Task` in `load()`.
    func loadAsync() async {
        loadGeneration += 1
        let generation = loadGeneration
        let listing = activeListing
        let source = source
        isLoading = true
        errorMessage = nil
        guard let source else {
            // Unreachable through the app: `MangaDetailView` adopts the registry on appear,
            // before it loads. Stated rather than assumed, because a silent empty chapter
            // list reads as "this manga has none".
            if !showSavedChapters(of: listing) { errorMessage = "No source is available for this title." }
            if generation == loadGeneration { isLoading = false }
            return
        }
        do {
            let detail = try await source.mangaDetail(id: listing.mangaId)
            guard generation == loadGeneration, activeListing == listing else { return }
            self.description = detail.description
            self.authors = detail.authors
            self.detailTags = detail.tags
            self.tags = detail.tags.map(\.name)
            self.contentRating = detail.contentRating
            self.status = detail.status
            self.year = detail.year
            self.readingModeHint = detail.readingMode ?? ReadingMode.hinted(byTags: detail.tags.map(\.name))

            let chapters = try await source.chapters(mangaId: listing.mangaId)
            guard generation == loadGeneration, activeListing == listing else { return }
            self.isShowingSavedChapters = false
            self.chapters = chapters
        } catch {
            guard generation == loadGeneration, activeListing == listing else { return }
            if !showSavedChapters(of: listing) { self.errorMessage = error.localizedDescription }
        }
        guard generation == loadGeneration, activeListing == listing else { return }
        isLoading = false

    }
}
