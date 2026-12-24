import SwiftUI

/// The covers a title's Source offers, with the usual one first (ADR-0031). Choosing one
/// applies it everywhere the app shows the title and closes the sheet.
struct CoverPicker: View {
    let manga: Manga
    @ObservedObject var covers: CoverOptionsModel

    @EnvironmentObject private var coverChoices: CoverChoiceStore
    @EnvironmentObject private var registry: SourceRegistry
    @EnvironmentObject private var works: WorkStore
    @EnvironmentObject private var workSources: WorkSourcesCoordinator
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var workID: WorkID? { works.workId(for: ListingKey(manga)) }

    /// Aligned at the top, so covers in a row line up when one label takes more lines.
    private var columns: [GridItem] {
        CoverGrid.columns(isRegularWidth: horizontalSizeClass == .regular,
                          isAccessibilitySize: dynamicTypeSize.isAccessibilitySize)
            .map { GridItem($0.size, spacing: $0.spacing, alignment: .top) }
    }

    var body: some View {
        let chosen = workID.flatMap { coverChoices.activeChoice(for: $0) }
        let policy = registry.coverImagePolicy(for: covers.listing?.sourceId)
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, alignment: .leading, spacing: Gutter.section) {
                    CoverPickerCell(url: manga.coverURL, pagePolicy: registry.coverImagePolicy(for: manga.sourceId),
                                    label: "Usual cover", isCurrent: chosen == nil) {
                        if let workID { coverChoices.clearChoice(for: workID) }
                        dismiss()
                    }
                    .accessibilityIdentifier("usualCover")
                    ForEach(covers.options) { option in
                        CoverPickerCell(url: option.cover.url, pagePolicy: policy, label: option.label,
                                        isCurrent: chosen?.url == option.cover.url
                                            && chosen?.listing == covers.listing) {
                            choose(option)
                        }
                    }
                }
                .padding(Gutter.page)
            }
            .background(Ink.background)
            .navigationTitle("Choose cover")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }

    private func choose(_ option: CoverOption) {
        guard let listing = covers.listing else { return }
        coverChoices.choose(option.cover.url, from: listing, for: workSources.ensureWork(for: manga))
        dismiss()
    }
}

private struct CoverPickerCell: View {
    let url: URL?
    let pagePolicy: PageImagePolicy?
    let label: String
    let isCurrent: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Color.clear
                    .aspectRatio(Gutter.coverWidth / Gutter.coverHeight, contentMode: .fit)
                    .overlay {
                        CachedAsyncImage(url: url, pagePolicy: pagePolicy) { phase in
                            switch phase {
                            case .success(let image): image.resizable().scaledToFill()
                            case .empty: CoverPlaceholder(showsSpinner: url != nil)
                            default: CoverPlaceholder()
                            }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Gutter.cardRadius))
                    .overlay(
                        RoundedRectangle(cornerRadius: Gutter.cardRadius)
                            .strokeBorder(isCurrent ? Ink.seal : Ink.hairline, lineWidth: isCurrent ? 3 : 1)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).foregroundStyle(Ink.primary)
                    if isCurrent {
                        Label("In use", systemImage: "checkmark")
                            .labelStyle(.titleAndIcon)
                            .foregroundStyle(Ink.secondary)
                    }
                }
                .font(.footnote)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}
