import SwiftUI

/// One row of covers per Source. The heading opens that Source's full results.
struct AllSourcesResults: View {
    @ObservedObject var search: AllSourcesSearch
    let hasSearched: Bool
    let searchedName: SearchedName
    let onRetry: () -> Void
    let open: (String) -> Void

    var body: some View {
        if !hasSearched {
            InkEmptyState(symbol: "magnifyingglass", title: "Search all sources",
                          message: "Find manga by title in every source you have installed.")
                .frame(minHeight: 360)
        } else if search.foundNothing {
            InkEmptyState(symbol: "magnifyingglass", title: "No results", message: "No titles matched your search on any source.")
                .frame(minHeight: 360)
        } else {
            ForEach(search.sections) { section in
                VStack(alignment: .leading, spacing: 8) {
                    heading(section)
                    content(section)
                }
            }
        }
    }

    private func heading(_ section: AllSourcesSearch.Section) -> some View {
        Button { open(section.id) } label: {
            HStack(spacing: 6) {
                SourceLogoView(name: section.name, size: 18)
                Text(section.name)
                    .font(.system(.title3, design: .serif).weight(.bold))
                    .foregroundStyle(Ink.primary)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Ink.secondary)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Gutter.page)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(section.name)
        .accessibilityIdentifier("searchSection.\(section.name)")
        .accessibilityHint("Shows all results from this source")
        .accessibilityAddTraits([.isButton, .isHeader])
    }

    @ViewBuilder
    private func content(_ section: AllSourcesSearch.Section) -> some View {
        switch section.state {
        case .loading:
            InkLoading("Searching \(section.name)")
                .frame(maxWidth: .infinity, minHeight: 80)
        case .failed(let message):
            VStack(alignment: .leading, spacing: 4) {
                InkNotice(message)
                Button("Try again", action: onRetry)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Ink.seal)
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, Gutter.page)
        case .found(let items, let unreadableRatings):
            if unreadableRatings { InkNotice(MangaListingPage.ratingNotice).padding(.horizontal, Gutter.page) }
            if items.isEmpty {
                Text("No matches")
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                    .padding(.horizontal, Gutter.page)
            } else {
                MangaRail(items: items, searchedName: searchedName)
            }
        }
    }
}
