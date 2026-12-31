//
//  HomeView.swift
//  Etoki
//

import SwiftUI
import UniformTypeIdentifiers

/// Home, minus one thing it cannot do for itself: a `@StateObject` is built in `init`,
/// which runs before the environment exists, so `HomeScreen` below cannot read the graph's
/// registry there. This wrapper reads it — in a `body`, where the environment does exist —
/// and hands it over as a plain argument. Without it the view model could only reach
/// `SourceRegistry.shared`, which is the graph's registry in production and a different
/// object under a UI-test fixture.
struct HomeView: View {
    @EnvironmentObject private var registry: SourceRegistry

    var body: some View {
        HomeScreen(registry: registry)
    }
}

struct UnavailableSourceView: View {
    @Environment(\.selectAppTab) private var selectAppTab
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        InkEmptyState(symbol: "externaldrive.badge.xmark", title: "Source unavailable",
                      message: "This title's Source is not installed. Add its repository in Settings to read it.",
                      actionTitle: "Open Settings",
                      // Leaves this page too: Downloads opens it inside the Settings tab, where
                      // choosing that tab alone would change nothing.
                      action: { dismiss(); selectAppTab(.settings) })
    }
}

/// What the Continue reading card or the carousel opened, fixed at the tap.
private enum OpenedTitle: Hashable {
    case reader(ReadingEntry)
    case details(Manga)
}

private struct HomeScreen: View {
    @EnvironmentObject private var downloads: DownloadCenter
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var vm: HomeViewModel
    @ObservedObject private var registry: SourceRegistry

    init(registry: SourceRegistry) {
        _registry = ObservedObject(wrappedValue: registry)
        _vm = StateObject(wrappedValue: HomeViewModel(registry: registry))
    }

    @EnvironmentObject private var engine: RecommendationEngine
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var works: WorkStore
    @EnvironmentObject private var updates: UpdateStateStore
    @Environment(\.selectAppTab) private var selectAppTab
    @Environment(\.openAddRepository) private var openAddRepository
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("settings.showAdultSources") private var showAdultSources = false
    @Environment(\.imageCache) private var imageCache
    @State private var showingImporter = false
    @State private var opened: OpenedTitle?
    @EnvironmentObject private var importer: LocalImportViewModel
    @EnvironmentObject private var consent: AnalyticsConsentStore
    @EnvironmentObject private var analytics: AnalyticsRecorder

    var body: some View {
        let resumable = ContinueReading.choose(history: history, works: works, library: library,
                                               updates: updates, registry: registry)
        NavigationStack {
            Group {
                if let source = vm.source {
                    feed(source, resumable: resumable)
                } else {
                    sourcelessHome(resumable: resumable)
                }
            }
            .background(Ink.background)
            .navigationTitle("Home")
            .navigationBarTitleDisplayMode(.large)
            // Driven by a value captured on the tap. A link inside the card would go away with
            // the card when the reader finishes the chapter, and could take the reader with it.
            .navigationDestination(item: $opened, destination: destination)
            .fileImporter(isPresented: $showingImporter,
                          allowedContentTypes: LocalImportViewModel.allowedContentTypes,
                          allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { importer.importFiles(urls) }
            }
        }
    }

    /// The card, then the usage notice. Both are absent for most launches.
    @ViewBuilder
    private func topCards(_ resumable: ContinueReading?) -> some View {
        if let resumable {
            ContinueReadingCard(item: resumable) {
                opened = resumable.step == .resume ? .reader(resumable.entry) : .details(resumable.entry.asManga)
            }
            .padding(.horizontal, Gutter.page)
        }
        if consent.shouldShowNotice {
            AnalyticsNotice()
                .padding(.horizontal, Gutter.page)
        }
    }

    @ViewBuilder
    private func destination(_ opened: OpenedTitle) -> some View {
        switch opened {
        case .details(let manga):
            MangaDetailView(manga: manga, registry: registry)
        case .reader(let entry):
            if let source = downloads.readerSource(for: entry.asManga) {
                ReaderView(manga: entry.asManga, chapter: entry.asChapter, source: source,
                           imageCache: imageCache, initialPosition: entry.position)
            } else {
                UnavailableSourceView()
            }
        }
    }

    /// Home without a browse Source: imported files can still be resumed.
    @ViewBuilder
    private func sourcelessHome(resumable: ContinueReading?) -> some View {
        if resumable != nil || consent.shouldShowNotice || dynamicTypeSize.isAccessibilitySize {
            ScrollView {
                VStack(alignment: .leading, spacing: Gutter.section) {
                    topCards(resumable)
                    noSourcesState
                }
                .padding(.vertical, Gutter.page)
            }
        } else {
            noSourcesState
        }
    }

    @ViewBuilder
    private var newChapters: some View {
        let updateSummaries = LibraryUpdatesPresentation.summaries(
            works: works, library: library, history: history, updates: updates)
        let discoveredUpdates = updateSummaries.filter { $0.newlyDiscoveredCount > 0 }
        if library.items.isEmpty {
            noSavedWorksState
        } else {
            VStack(alignment: .leading, spacing: 0) {
                UpdatesHeader(
                    updatedTitles: discoveredUpdates.count,
                    lastChecked: updateSummaries.compactMap(\.lastSuccessfulCheck).max(),
                    isRefreshing: library.isRefreshing,
                    refresh: refreshUpdates
                )
                let recoverySources = Set(updateSummaries.flatMap(\.recoverySummaries)).sorted()
                if !recoverySources.isEmpty {
                    InkNotice("Couldn't check \(recoverySources.joined(separator: ", ")). Try again.")
                        .padding(.horizontal, Gutter.page)
                        .padding(.bottom, 4)
                }
                ForEach(LibraryUpdatesPresentation.homeSummaries(discoveredUpdates)) { summary in
                    WorkUpdateRow(summary: summary)
                        .padding(.horizontal, Gutter.page)
                }
            }
        }
    }

    /// Which Source the sections beneath come from, and what went wrong loading them.
    @ViewBuilder
    private var sourceChoice: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Browse from")
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .padding(.horizontal, Gutter.page)

            SourceChipBar(
                sources: registry.visibleSources(includeAdult: showAdultSources),
                activeID: registry.activeSourceID
            ) { id in
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                    registry.activeSourceID = id
                }
            }
        }

        if vm.unreadableRatings {
            InkNotice(MangaListingPage.ratingNotice).padding(.horizontal, Gutter.page)
        }
        if let err = vm.errorMessage {
            VStack(alignment: .leading, spacing: 10) {
                InkNotice("Home couldn't update. \(err)")
                // Frame and content shape on the label, not the button (#326).
                Button(action: vm.refresh) {
                    Text("Try Home Again")
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                    .font(.subheadline.bold())
                    .foregroundStyle(Ink.seal)
            }
            .padding(.horizontal, Gutter.page)
        }

        if vm.isLoading && vm.popular.isEmpty {
            loadingRail
        }
    }

    // Takes the browse source as a value so the escaping "See all" fetch closures
    // don't reach back into MainActor-isolated state.
    private func feed(_ source: MangaSource, resumable: ContinueReading?) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Gutter.section) {
                topCards(resumable)
                newChapters

                // Personalized rail #0 — hidden until there's enough reading signal,
                // except when the engine reports the gate can never open (ADR-0015).
                if !engine.recommendations.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HomeSectionHeader(title: "For you") {
                            // Recommendations are a bounded ranked list, so the
                            // grid loads the full pool once then ends (offset > 0
                            // → empty page → PagedMangaLoader stops).
                            CategoryGridView(
                                title: "For you",
                                initialItems: engine.recommendations.map(\.manga),
                                pagedFetch: { _, offset in
                                    offset == 0 ? await engine.rankedRecommendations() : []
                                })
                        }
                        RecommendationCarousel(
                            items: engine.recommendations,
                            onNotInterested: { engine.markNotInterested($0) },
                            onMoreLikeThis: { engine.markMoreLikeThis($0) },
                            onOpen: { manga, rank in
                                let reason = engine.recommendations.first(where: { $0.manga.id == manga.id })?.reasonKind ?? .other
                                analytics.forYouOpened(manga: manga, rank: rank, reason: reason)
                                opened = .details(manga)
                            }
                        )
                        // Only when the rail is thinner than the history behind it.
                        // At parity it renders nothing — see ForYouBasisNotice.
                        if case .ready(let tagged, let of) = engine.railState, tagged < of {
                            ForYouBasisNotice(tagged: tagged, of: of)
                        }
                    }
                    .onAppear { analytics.forYouShown(count: engine.recommendations.count) }
                } else if engine.railState == .noTaggableSignal {
                    // The only closed gate that gets words. `building` and
                    // `needMoreReading` still render nothing, deliberately: a
                    // first-launch reader does not need the recommender's internals
                    // reported as a progress bar (ADR-0015).
                    ForYouUnavailableNotice()
                }

                sourceChoice

                let titles = source.homeRailTitles.count >= 3 ? source.homeRailTitles : ["Popular", "Recently Updated", "Newly Added"]

                if source.homeFeedCapabilities.contains(.popular) {
                    section(titles[0],
                            items: vm.popular,
                            stamp: yearStamp,
                            pagedFetch: { limit, offset in
                                try await source.popular(limit: limit, offset: offset)
                            })
                }

                if source.homeFeedCapabilities.contains(.latestUpdates) {
                    section(titles[1],
                            items: vm.latestUpdates.map { $0.manga },
                            stamp: source.latestRailShowsNewBadge ? { _ in "New" } : yearStamp,
                            tinted: source.latestRailShowsNewBadge,
                            // Pages the underlying chapter feed, which dedupes down to far
                            // fewer manga — so ask for a bigger page to still fill a screen.
                            pageSize: 48,
                            pagedFetch: { limit, offset in
                                try await source
                                    .latestUpdates(limitTitles: limit, offset: offset)
                                    .map { $0.manga }
                            })
                }

                if source.homeFeedCapabilities.contains(.newTitles) {
                    section(titles[2],
                            items: vm.newTitles,
                            stamp: yearStamp,
                            pagedFetch: { limit, offset in
                                try await source.newTitles(limit: limit, offset: offset)
                            }, showEmptyContinuation: vm.newTitlesCanContinue, listingFetch: { limit, offset in
                                try await source.listingPage(operation: "newTitles", query: "", limit: limit, offset: offset)
                            })
                }
            }
            .padding(.top, 4)
            .padding(.bottom, 32)
        }
        .task(id: registry.activeSourceID) { vm.loadHome() }
        .task { engine.load() }
        // Pull-to-refresh reseeds the exploration mix and rebuilds from the latest
        // reading signal — the only way a cold-start rail surfaces (or reshuffles)
        // without relaunching, since the Home tab stays alive so `.task` fires once.
        .refreshable { await engine.refresh() }
        .onChange(of: showAdultSources) { _, _ in
            // ADR-0022 A6: the switch changes which titles discovery may show.
            vm.refresh()
            Task { await engine.refresh() }
        }
    }

    private var noSourcesState: some View {
        InkEmptyState(
            symbol: "books.vertical",
            title: "No sources installed",
            message: "Import CBZ, ZIP, CBR, RAR, EPUB or PDF files from Files. Etoki does not provide or host content.",
            actionTitle: "Import from Files",
            action: { showingImporter = true },
            secondaryActionTitle: "Add a repository",
            secondaryAction: openAddRepository
        )
    }

    // A titled section: header + rail. Hidden until it has content.
    @ViewBuilder
    private func section(_ title: String,
                         items: [Manga],
                         stamp: @escaping (Manga) -> String?,
                         tinted: Bool = false,
                         pageSize: Int = 24,
                         pagedFetch: @escaping (_ limit: Int, _ offset: Int) async throws -> [Manga],
                         showEmptyContinuation: Bool = false,
                         listingFetch: ((_ limit: Int, _ offset: Int) async throws -> MangaListingPage)? = nil) -> some View {
        if !items.isEmpty || showEmptyContinuation {
            VStack(alignment: .leading, spacing: 6) {
                HomeSectionHeader(title: title) {
                    CategoryGridView(title: title, initialItems: items,
                                     pageSize: pageSize, pagedFetch: pagedFetch, listingFetch: listingFetch)
                }
                MangaRail(items: items, stampFor: stamp, stampTinted: tinted)
            }
        }
    }

    private func yearStamp(_ manga: Manga) -> String? {
        manga.year.map { String($0) }
    }

    private func refreshUpdates() {
        guard !library.isRefreshing else { return }
        Task {
            await library.refresh()
            let summaries = LibraryUpdatesPresentation.summaries(
                works: works, library: library, history: history, updates: updates)
            let failed = Set(summaries.flatMap(\.recoverySummaries))
            let announcement = failed.isEmpty
                ? "Library updates complete"
                : "Library updates complete. Some sources need another check."
            UIAccessibility.post(notification: .announcement, argument: announcement)
        }
    }

    private var noSavedWorksState: some View {
        VStack(alignment: .leading, spacing: 10) {
            InkSectionHeader("Keep your library current")
            Text("Save titles to your Library to keep their chapters current.")
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .padding(.horizontal, Gutter.page)
            Button("Search Titles") { selectAppTab(.search) }
            .font(.subheadline.bold())
            .foregroundStyle(Ink.seal)
            .padding(.horizontal, Gutter.page)
            .frame(minHeight: 44)
        }
    }

    // Skeleton rail shown on first load.
    //
    // The four tiles are one visual device, not four things (issue #109, checklist 7.3).
    // Left alone they became four consecutive silent focus stops under a heading that said
    // only "Loading" — a reader who cannot see the empty covers swiped through four
    // elements that announced nothing to learn nothing. Hidden, the rail is one sentence
    // naming what is loading and from where.
    private var loadingRail: some View {
        VStack(alignment: .leading, spacing: 14) {
            InkSectionHeader("Loading")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Gutter.rail) {
                    ForEach(0..<4, id: \.self) { _ in
                        CoverPlaceholder(showsSpinner: true)
                            .frame(width: Gutter.coverWidth, height: Gutter.coverHeight)
                            .clipShape(RoundedRectangle(cornerRadius: Gutter.cardRadius))
                    }
                }
                .padding(.horizontal, Gutter.page)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading titles from \(vm.source?.name ?? "source")")
        }
    }
}

/// A quiet inline error notice in the app's voice — seal-tinted, not alarming red.
struct InkNotice: View {
    let message: String
    init(_ message: String) { self.message = message }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle")
                .foregroundStyle(Ink.seal)
            Text(message)
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Ink.sealSoft))
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    let library = LibraryStore()
    let history = HistoryStore()
    let taste = TasteProfileStore()
    let works = WorkStore()
    return HomeView()
        .environmentObject(SourceRegistry.shared)
        .environmentObject(library)
        .environmentObject(history)
        .environmentObject(taste)
        .environmentObject(works)
        .environmentObject(LocalImportViewModel())
        .environmentObject(UpdateStateStore(works: works))
        .environmentObject(RecommendationEngine(history: history, library: library,
                                                profileStore: taste, workStore: works,
                                                source: { SourceRegistry.shared.externalIdSource }))
}
