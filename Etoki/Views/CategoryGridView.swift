//
//  CategoryGridView.swift
//  Etoki
//
//  A full-screen 3-wide grid for a Home category (e.g. "Popular"), pushed onto
//  the Home navigation stack when the user taps "See all". Reuses
//  `MangaCoverCard` in fill mode, mirroring the Library grid.
//

import SwiftUI

struct CategoryGridView: View {
    @EnvironmentObject private var registry: SourceRegistry
    let title: String
    /// Shown only until page one arrives, so pushing in from a rail doesn't flash an
    /// empty grid. Deliberately NOT seeded into the loader: that would populate its
    /// `seenIDs`, making page one read as all-duplicates and ending the feed at once.
    private let pagedFetch: (_ limit: Int, _ offset: Int) async throws -> [Manga]

    @StateObject private var loader: PagedMangaLoader
    @State private var loadedOnce = false
    @AppStorage("settings.showAdultSources") private var showAdultSources = false
    private let listingFetch: ((_ limit: Int, _ offset: Int) async throws -> MangaListingPage)?

    private let columns = [
        GridItem(.adaptive(minimum: 104, maximum: 180), spacing: Gutter.rail)
    ]

    /// An infinite-scroll grid over a paged feed.
    /// - Parameter pageSize: Raise it for feeds that shrink after server-side dedupe
    ///   (latest-updates pages chapters, not manga), so a page still fills a screen.
    init(title: String,
         initialItems: [Manga] = [],
         pageSize: Int = 24,
         pagedFetch: @escaping (_ limit: Int, _ offset: Int) async throws -> [Manga],
         listingFetch: ((_ limit: Int, _ offset: Int) async throws -> MangaListingPage)? = nil) {
        self.title = title
        self.pagedFetch = pagedFetch
        self.listingFetch = listingFetch
        _loader = StateObject(wrappedValue: PagedMangaLoader(pageSize: pageSize))
    }

    var body: some View {
        ScrollView {
            content
        }
        .background(Ink.background)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: showAdultSources) {
            loadedOnce = true
            if let listingFetch {
                loader.loadPages(fetch: listingFetch)
            } else { loader.load(fetch: pagedFetch) }
        }
    }

    @ViewBuilder
    private var content: some View {
        if loader.unreadableRatings { InkNotice(MangaListingPage.ratingNotice).padding(Gutter.page) }
        if loader.items.isEmpty && loader.hasMore && !loader.isLoading {
            Button("Continue loading titles") { loader.retry() }.frame(minHeight: 44)
        }
        if let error = loader.errorMessage, loader.items.isEmpty {
            VStack(spacing: 14) {
                InkNotice(error)
                Button("Try again") { loader.retry() }
                    .font(.inkMono(12, weight: .semibold))
                    .foregroundStyle(Ink.seal)
            }
            .padding(Gutter.page)
        } else if loader.items.isEmpty && loader.isLoading {
            // Page one is still in flight — hold the rail's covers in place.
            InkLoading("Loading \(title)")
        } else if loader.items.isEmpty && loadedOnce {
            InkEmptyState(
                symbol: "tray",
                title: "No results",
                message: "Nothing found for \(title)."
            )
            .padding(.top, 80)
        } else {
            PagedMangaGrid(loader: loader)
                .padding(.top, 8)
                .padding(.bottom, 32)
        }
    }

}
