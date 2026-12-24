import SwiftUI

/// The cover of the Work a Listing belongs to: the one the reader chose, or the Listing's own
/// (ADR-0031). Every screen that shows a title's cover uses this. A list that compares Sources
/// uses `CachedAsyncImage` with each Listing's own cover instead.
struct WorkCoverImage<Content: View>: View {
    @EnvironmentObject private var coverChoices: CoverChoiceStore
    /// Observed so a Source that comes or goes changes the cover while the screen is up.
    @EnvironmentObject private var registry: SourceRegistry
    /// Nil for art that belongs to no Listing, such as MyAnimeList's.
    let listing: ListingKey?
    let ownURL: URL?
    @ViewBuilder let content: (AsyncImagePhase) -> Content

    init(listing: ListingKey?, ownURL: URL?, @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
        self.listing = listing
        self.ownURL = ownURL
        self.content = content
    }

    init(manga: Manga, @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
        self.init(listing: ListingKey(manga), ownURL: manga.coverURL, content: content)
    }

    var body: some View {
        CachedAsyncImage(candidates: coverChoices.candidates(for: listing, ownURL: ownURL), content: content)
    }
}
