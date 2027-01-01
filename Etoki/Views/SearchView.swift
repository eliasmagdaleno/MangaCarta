//
//  SearchView.swift
//  Etoki
//

import SwiftUI

/// The same two-step as `HomeView`, for the same reason: a `@StateObject` built in `init`
/// cannot see the environment, so the registry is read here and passed down as a value.
struct SearchView: View {
    @EnvironmentObject private var registry: SourceRegistry

    var body: some View {
        SearchScreen(registry: registry)
    }
}

private struct SearchScreen: View {
    @StateObject private var vm: SearchViewModel
    @ObservedObject private var registry: SourceRegistry

    init(registry: SourceRegistry) {
        _registry = ObservedObject(wrappedValue: registry)
        _vm = StateObject(wrappedValue: SearchViewModel(registry: registry))
    }

    @AppStorage("settings.showAdultSources") private var showAdultSources = false
    @Environment(\.selectAppTab) private var selectAppTab
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var query = ""
    @EnvironmentObject private var analytics: AnalyticsRecorder

    var body: some View {
        NavigationStack {
            Group {
            if let source = vm.source {
            ScrollViewReader { proxy in
            ScrollView {
                // Not lazy: the results are a lazy grid already, and one inside a lazy stack could keep
                // adding and removing rows for ever once scrolled, which froze the app on an iPad mini.
                VStack(alignment: .leading, spacing: Gutter.section) {
                    // Search source picker — same chip bar as Home, but it only
                    // scopes search and never changes the app-wide active source.
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Search source · only affects these results", systemImage: "line.3.horizontal.decrease.circle")
                            .font(.footnote)
                            .foregroundStyle(Ink.secondary)
                            .padding(.horizontal, Gutter.page)

                        SourceChipBar(
                            sources: registry.visibleSources(includeAdult: showAdultSources),
                            activeID: vm.selectedSourceID ?? registry.activeSourceID,
                            accessibilityVerb: "Search",
                            isAllSelected: vm.searchesAll,
                            onSelectAll: vm.searchableSources.count > 1 ? { choose { vm.selectAll() } } : nil
                        ) { id in
                            choose { vm.selectSource(id: id) }
                        }
                    }
                    .id(Self.top)

                    if vm.searchesAll {
                        AllSourcesResults(search: vm.all, hasSearched: vm.hasSearched,
                                          searchedName: SearchedName(query), onRetry: { vm.retry() },
                                          open: { id in choose { vm.selectSource(id: id) } })
                    } else if source.supportsSearch { SearchResults(
                        loader: vm.loader,
                        hasSearched: vm.hasSearched,
                        sourceName: source.name,
                        searchedName: SearchedName(query),
                        onRetry: { vm.retry() }
                    ) }
                }
                .padding(.top, 4)
                .padding(.bottom, 32)
            }
            .background(Ink.background)
            .onChange(of: vm.resultsID) { proxy.scrollTo(Self.top, anchor: .top) }
            }
            .navigationTitle("Search")
            .modifier(SearchAvailability(enabled: vm.searchesAll || source.supportsSearch, query: $query))
            .onChange(of: query) { _, newValue in
                vm.queryChanged(newValue)
            }
            .onChange(of: showAdultSources) { _, newValue in
                // If the source being searched just got hidden, fall back to the
                // app's active (non-adult) source.
                let visible = registry.visibleSources(includeAdult: newValue)
                let current = vm.selectedSourceID ?? registry.activeSourceID
                vm.adultContentChanged(searchedSourceIsVisible: visible.contains { $0.id == current },
                                       fallbackID: registry.activeSourceID)
            }
            } else {
                InkEmptyState(
                    symbol: "books.vertical",
                    title: "No sources installed",
                    message: "Add a repository you trust in Settings to install Sources. Etoki does not provide or host content.",
                    actionTitle: "Open Settings",
                    action: { selectAppTab(.settings) }
                )
            }
            }
            .onAppear { vm.searchStarted = analytics.searchUsed }
        }
    }

    /// The first row, which a cleared or replaced set of results scrolls back to.
    private static let top = "searchTop"

    private func choose(_ change: () -> Void) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2), change)
    }
}

private struct SearchAvailability: ViewModifier {
    let enabled: Bool
    @Binding var query: String
    @ViewBuilder func body(content: Content) -> some View {
        if enabled {
            content.pinnedSearchField(text: $query, prompt: "Search titles")
        } else {
            content
        }
    }
}

/// The state-dependent body below the source picker: idle prompt, spinner,
/// error notice, empty result, or the paged results grid. Observes the loader
/// directly so it re-renders as pages arrive.
private struct SearchResults: View {
    @ObservedObject var loader: PagedMangaLoader
    let hasSearched: Bool
    let sourceName: String
    let searchedName: SearchedName
    let onRetry: () -> Void

    var body: some View {
        if loader.unreadableRatings { InkNotice(MangaListingPage.ratingNotice).padding(.horizontal, Gutter.page) }
        if loader.items.isEmpty && loader.hasMore && !loader.isLoading && loader.errorMessage == nil {
            Button("Continue loading titles") { loader.retry() }
                .frame(minHeight: 44)
        }
        if !hasSearched {
            emptyState(
                title: "Search \(sourceName)",
                message: "Find manga by title. Results come from the source selected above."
            )
        } else if let error = loader.errorMessage, loader.items.isEmpty {
            VStack(spacing: 14) {
                InkNotice(error)
                Button("Try again", action: onRetry)
                    .font(.inkMeta(12, weight: .semibold))
                    .foregroundStyle(Ink.seal)
            }
            .padding(.horizontal, Gutter.page)
        } else if loader.items.isEmpty && loader.isLoading {
            InkLoading("Searching \(sourceName)")
                .frame(maxWidth: .infinity)
                .padding(.top, 80)
        } else if loader.items.isEmpty && !loader.hasMore {
            emptyState(
                title: "No results",
                message: "No titles matched your search on \(sourceName)."
            )
        } else {
            PagedMangaGrid(loader: loader, searchedName: searchedName)
        }
    }

    private func emptyState(title: String, message: String) -> some View {
        InkEmptyState(symbol: "magnifyingglass", title: title, message: message)
            .frame(minHeight: 360)
    }
}

#Preview {
    SearchView()
        .environmentObject(SourceRegistry.shared)
}
