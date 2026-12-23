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
    /// Fetch afresh: a retained rail seed may have been loaded under a different adult policy.
    private let pagedFetch: (_ limit: Int, _ offset: Int) async throws -> [Manga]

    @StateObject private var loader: PagedMangaLoader
    @State private var loadedOnce = false
    @AppStorage("settings.showAdultSources") private var showAdultSources = false
    private let listingFetch: ((_ limit: Int, _ offset: Int) async throws -> MangaListingPage)?

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var columns: [GridItem] {
        CoverGrid.columns(isRegularWidth: horizontalSizeClass == .regular,
                          isAccessibilitySize: dynamicTypeSize.isAccessibilitySize)
    }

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
        _loader = StateObject(wrappedValue: PagedMangaLoader(pageSize: pageSize, initialItems: initialItems))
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
            loader.loadCategory(showAdult: showAdultSources) { limit, offset in
                if let listingFetch { return try await listingFetch(limit, offset) }
                let items = try await pagedFetch(limit, offset)
                return MangaListingPage(items: items, consumed: limit, hasMore: !items.isEmpty)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if loader.unreadableRatings { InkNotice(MangaListingPage.ratingNotice).padding(Gutter.page) }
        if loader.items.isEmpty && loader.hasMore && !loader.isLoading && loader.errorMessage == nil {
            Button("Continue loading titles") { loader.retry() }.frame(minHeight: 44)
        }
        if let error = loader.errorMessage, loader.items.isEmpty {
            VStack(spacing: 14) {
                InkNotice(error)
                Button("Try again") { loader.retry() }
                    .font(.inkMeta(12, weight: .semibold))
                    .foregroundStyle(Ink.seal)
            }
            .padding(Gutter.page)
        } else if loader.items.isEmpty && loader.isLoading {
            if loader.initialItems.isEmpty { InkLoading("Loading \(title)") } else { seededGrid }
        } else if loader.items.isEmpty && loadedOnce && !loader.hasMore {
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

    private var seededGrid: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: Gutter.section) {
            ForEach(loader.initialItems) { manga in
                NavigationLink(destination: MangaDetailView(manga: manga, registry: registry)) {
                    MangaCoverCard(title: manga.title, coverURL: manga.coverURL,
                                   coverPolicy: registry.coverImagePolicy(for: manga.sourceId),
                                   stamp: manga.year.map { String($0) }, fill: true)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Gutter.page)
        .padding(.top, 8)
        .padding(.bottom, 32)
    }

}
