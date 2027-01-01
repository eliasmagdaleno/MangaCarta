//
//  BookmarksView.swift
//  Etoki
//
//  The "Library" tab: manga saved by the user organized into collections.
//  Renders saved items as a grid filtered by selected collection tab,
//  with quick collection management.
//

import SwiftUI
import UniformTypeIdentifiers

struct BookmarksView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var works: WorkStore
    @EnvironmentObject private var updates: UpdateStateStore
    @EnvironmentObject private var registry: SourceRegistry
    @EnvironmentObject private var workSources: WorkSourcesCoordinator
    @Environment(\.listingCountCache) private var listingCountCache
    @Environment(\.extensionComposition) private var extensionComposition
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openAddRepository) private var openAddRepository

    @State private var selectedCollectionId: String
    @AppStorage(LibrarySort.storageKey) private var sort = LibrarySort.added
    @AppStorage(LibraryCoverSize.storageKey) private var coverSize = LibraryCoverSize.standard
    @State private var unreadOnly = false
    /// Not a link in the grid: finishing a title takes it out of "Unread only", and a link that
    /// disappears can take the open page, and the reader on it, along.
    @State private var openedItem: LibraryItem?
    @State private var query = ""
    @State private var showingManagementSheet = false
    @State private var showingDownloads = false
    @State private var showingMigrateSheet = false
    @State private var refreshBannerMessage: String? = nil
    @State private var showingRefreshBanner = false
    @State private var refreshSucceeded = true
    @State private var showingImporter = false
    @State private var showingListImport = false
    @State private var localItemToDelete: LibraryItem?
    @State private var deletionError: String?
    @EnvironmentObject private var importer: LocalImportViewModel
    @EnvironmentObject private var localDetails: LocalDetailsCoordinator
    @EnvironmentObject private var localDetailsStore: LocalDetailsStore
    @EnvironmentObject private var workNavigator: WorkNavigator
    /// True only for the Library tab's own instance, so a copy pushed from Home never
    /// answers a notification as well.
    private let opensNotifiedWorks: Bool

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var columns: [GridItem] {
        CoverGrid.columns(size: coverSize, isRegularWidth: horizontalSizeClass == .regular,
                          isAccessibilitySize: dynamicTypeSize.isAccessibilitySize)
    }

    init(opensNotifiedWorks: Bool = false) {
        _selectedCollectionId = State(initialValue: "all")
        self.opensNotifiedWorks = opensNotifiedWorks
    }

    var body: some View {
        // #519: a healthy run draws Library once at launch and not again before the tap.
        // A view body takes `let _ =`, not `_ =`.
        // swiftlint:disable:next redundant_discardable_let
        let _ = NavigationDiagnostics.note("library body items=\(library.items.count)")
        NavigationStack {
            VStack(spacing: 0) {
                if !library.items.isEmpty {
                    collectionPickerBar
                }

                let displayedItems = displayedLibraryItems

                Group {
                    if library.items.isEmpty {
                        InkEmptyState(
                            symbol: "books.vertical",
                            title: "Your library is empty",
                            message: "Import CBZ, ZIP, CBR, RAR, EPUB or PDF files from Files. Etoki does not provide or host content.",
                            actionTitle: "Import from Files",
                            action: { showingImporter = true },
                            secondaryActionTitle: "Add a repository",
                            secondaryAction: openAddRepository,
                            linkTitle: "Import your MyAnimeList list",
                            linkAction: { showingListImport = true }
                        )
                    } else if displayedItems.isEmpty, isNarrowed {
                        noMatches
                    } else if displayedItems.isEmpty {
                        InkEmptyState(
                            symbol: "folder.badge.questionmark",
                            title: "No titles in this collection",
                            message: "Add a saved title to this collection, or manage which collections are shown.",
                            actionTitle: "Manage Collections",
                            action: { showingManagementSheet = true }
                        )
                    } else {
                        ScrollViewReader { proxy in
                        ScrollView {
                            Color.clear.frame(height: 0).id(Self.top)
                            if localDetails.needsAnswer {
                                LocalDetailsPrompt(answer: localDetails.setOn)
                                    .padding(.horizontal, Gutter.page)
                                    .padding(.top, 12)
                            }
                            LazyVGrid(columns: columns, alignment: .leading, spacing: Gutter.section) {
                                ForEach(displayedItems) { item in
                                    let unread = history.unreadCount(for: item)
                                    Button { openedItem = item } label: {
                                        MangaCoverCard(
                                            title: item.title,
                                            coverURL: item.coverURL,
                                            listing: ListingKey(item.asManga),
                                            badge: unread > 0 ? "\(unread)" : nil,
                                            isPinned: item.isPinned,
                                            fill: true
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button {
                                            withAnimation(reduceMotion ? nil : .default) {
                                                library.setPinned(!item.isPinned, for: item)
                                            }
                                        } label: {
                                            Label(item.isPinned ? "Unpin" : "Pin to top",
                                                  systemImage: item.isPinned ? "pin.slash" : "pin")
                                        }
                                        .accessibilityIdentifier("libraryPinToggle")
                                        if item.sourceId == LocalSource.sourceID {
                                            Button(role: .destructive) {
                                                localItemToDelete = item
                                            } label: {
                                                Label("Delete from Device", systemImage: "trash")
                                            }
                                        } else if let workID = workID(for: item) {
                                            let muted = updates.state(for: workID)?.isMuted == true
                                            Button {
                                                updates.setMuted(!muted, workId: workID)
                                            } label: {
                                                Label(muted ? "Unmute notifications" : "Mute notifications",
                                                      systemImage: muted ? "bell" : "bell.slash")
                                            }
                                            .accessibilityIdentifier("workMuteToggle")
                                        }
                                    }
                                    // The grid's only stable handle for UI tests; the label is
                                    // the title, which varies with whatever is in the library.
                                    .accessibilityIdentifier("libraryCoverCard")
                                    .accessibilityValue(mutedValue(for: item))
                                }
                            }
                            .padding(.horizontal, Gutter.page)
                            .padding(.top, 12)
                            .padding(.bottom, 32)
                        }
                        .background(Ink.background)
                        .refreshable {
                            await refreshLibrary()
                        }
                        // Matches start at the top, not wherever the covers were scrolled to.
                        .onChange(of: query) { proxy.scrollTo(Self.top, anchor: .top) }
                        }
                    }
                }
            }
            .overlay(alignment: .top) {
                if showingRefreshBanner, let message = refreshBannerMessage {
                    HStack(spacing: 8) {
                        if library.isRefreshing {
                            ProgressView()
                                .controlSize(.small)
                                .tint(Ink.seal)
                        } else {
                            Image(systemName: refreshSucceeded ? "checkmark.circle.fill" : "exclamationmark.circle")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Ink.seal)
                        }
                        Text(message)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Ink.primary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        Capsule()
                            .fill(Ink.surface)
                            .shadow(color: Color.black.opacity(0.15), radius: 8, x: 0, y: 4)
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(Ink.hairline, lineWidth: 1)
                    )
                    // One stop, not a silent spinner beside its own message (issue #109).
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(message)
                    .padding(.top, 8)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
            }
            .background(Ink.background)
            .navigationTitle("Library")
            .pinnedSearchField(text: $query, prompt: "Search your library")
            .autocorrectionDisabled()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingImporter = true } label: {
                        Label("Import", systemImage: "square.and.arrow.down")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await refreshLibrary() }
                    } label: {
                        Label("Refresh Library", systemImage: "arrow.clockwise")
                    }
                    .disabled(library.isRefreshing)
                    .accessibilityHint("Checks saved titles for new chapters")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Sort by", selection: $sort) {
                            ForEach(LibrarySort.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.menu)
                        Picker("Cover size", selection: $coverSize) {
                            ForEach(LibraryCoverSize.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.menu)
                        Toggle("Unread only", isOn: $unreadOnly)
                        Divider()
                        Button("Downloads") { showingDownloads = true }
                        Button("Manage Collections") { showingManagementSheet = true }
                        Button("Migrate Sources…") { showingMigrateSheet = true }
                    } label: {
                        Label("More", systemImage: "ellipsis.circle")
                    }
                    .accessibilityIdentifier("libraryMoreMenu")
                }
            }
            .sheet(isPresented: $showingManagementSheet) {
                CollectionManagementView()
            }
            .sheet(isPresented: $showingMigrateSheet) {
                LibraryMigrateSheet(library: library, works: works, coordinator: workSources,
                                    registry: registry, listingCountCache: listingCountCache,
                                    composition: extensionComposition)
            }
            // A tapped new-chapter notification opens Updates focused on its Work, never a
            // chapter and no longer the detail page (Updates spec, owner decision 2).
            .navigationDestination(isPresented: $showingDownloads) { DownloadsPage() }
            .navigationDestination(item: $openedItem) { MangaDetailView(manga: $0.asManga, registry: registry) }
            .navigationDestination(item: notifiedWork) { request in
                if request.destination == .detail, let manga = notifiedManga(request.work) {
                    MangaDetailView(manga: manga, registry: registry)
                } else {
                    UpdatesView(focusedWork: request.work, origin: request.origin)
                }
            }
            // A request for a Work no longer saved can't be answered; drop it rather than
            // leave it pending to open the page by surprise if the Work is saved again.
            .onReceive(workNavigator.$request) { request in
                guard opensNotifiedWorks, let request, notifiedManga(request.work) == nil else { return }
                workNavigator.request = nil
            }
            .sheet(isPresented: $showingListImport) { LibraryImportSheet() }
            .fileImporter(isPresented: $showingImporter,
                          allowedContentTypes: LocalImportViewModel.allowedContentTypes,
                          allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { importer.importFiles(urls) }
            }
            .confirmationDialog(
                "Delete \(localItemToDelete?.title ?? "this title") from this device?",
                isPresented: Binding(
                    get: { localItemToDelete != nil },
                    set: { if !$0 { localItemToDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let item = localItemToDelete {
                    Button("Delete from Device", role: .destructive) { deleteLocalItem(item) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The imported pages are removed from Etoki and can't be recovered. Reading history is kept.")
            }
            .alert("Couldn't delete from device", isPresented: Binding(
                get: { deletionError != nil },
                set: { if !$0 { deletionError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(deletionError ?? "The imported file could not be removed.")
            }
        }
    }

    /// The start of the covers, which a changed search scrolls back to.
    private static let top = "libraryTop"

    private func deleteLocalItem(_ item: LibraryItem) {
        guard let local = registry.source(id: LocalSource.sourceID) as? LocalSource else { return }
        Task {
            do {
                try await LocalLibraryDeletion(local: local.store, library: library, works: works, details: localDetailsStore)
                    .delete(itemId: item.id)
            } catch {
                deletionError = error.localizedDescription
            }
        }
    }

    private func refreshLibrary() async {
        guard !library.isRefreshing else { return }

        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
            refreshBannerMessage = "Updating library…"
            showingRefreshBanner = true
        }

        await library.refresh()

        let result = LibraryUpdatesPresentation.refreshResult(LibraryUpdatesPresentation.summaries(
            works: works, library: library, history: history, updates: updates, registry: registry))
        UINotificationFeedbackGenerator().notificationOccurred(result.succeeded ? .success : .warning)
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
            refreshSucceeded = result.succeeded
            refreshBannerMessage = result.message
        }
        UIAccessibility.post(notification: .announcement, argument: result.message)

        try? await Task.sleep(for: .seconds(4.5))
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
            showingRefreshBanner = false
        }
    }

    // MARK: - Collection Tab Bar

    private var collectionPickerBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if unreadOnly { unreadOnlyChip }

                // "All Manga" tab
                collectionTabChip(
                    id: "all",
                    title: "All",
                    count: library.items.count
                )

                updatesChip

                // Enabled collections tabs
                ForEach(library.enabledCollections) { collection in
                    let count = library.items(in: collection.id).count
                    collectionTabChip(
                        id: collection.id,
                        title: collection.name,
                        count: count
                    )
                }
            }
            .padding(.horizontal, Gutter.page)
            .padding(.vertical, 8)
        }
        // A scroll view draws on into the safe area, which on iPhone Duo holds the toolbar's buttons.
        .clippedAtSides()
        .background(Ink.surfaceAlt.opacity(0.5))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Ink.hairline)
                .frame(height: 1)
        }
    }

    /// Present only while the filter is on, so a shorter Library always says why.
    private var unreadOnlyChip: some View {
        Button { unreadOnly = false } label: {
            HStack(spacing: 5) {
                Text("Unread only").font(.subheadline.weight(.semibold))
                Image(systemName: "xmark").font(.caption.weight(.bold))
            }
            .foregroundStyle(Ink.background)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Capsule().fill(Ink.primary))
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Unread only")
        .accessibilityHint("Shows read titles again")
        .accessibilityIdentifier("libraryUnreadOnlyChip")
    }

    private var isNarrowed: Bool { unreadOnly || !query.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Nothing matched. Offers the one step that widens the result the most.
    private var noMatches: some View {
        let inCollection = selectedCollectionId != "all"
        return InkEmptyState(
            symbol: "magnifyingglass",
            title: "No matching titles",
            message: unreadOnly ? "Only titles with unread chapters are shown."
                : inCollection ? "This looked in one collection only." : "Check the spelling, or try another name for it.",
            actionTitle: unreadOnly ? "Show read titles too" : inCollection ? "Search all collections" : "Clear search",
            action: {
                if unreadOnly { unreadOnly = false } else if inCollection { selectedCollectionId = "all" } else { query = "" }
            }
        )
    }

    /// Not a filter: Updates is its own destination (spec 2026-11-09, entry point 2). The chip
    /// stays in the bar where readers already look for it, and pushes the screen.
    private var updatesChip: some View {
        let count = updatedWorkCount
        return NavigationLink {
            UpdatesView()
        } label: {
            HStack(spacing: 5) {
                Text("Updates")
                    .font(.subheadline.weight(.medium))
                Text("(\(count))")
                    .font(.caption)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(count > 0 ? Ink.seal : Ink.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Capsule().fill(Ink.surface))
            .overlay(Capsule().strokeBorder(Ink.hairline, lineWidth: 1))
            // Inside the label: a plain button's hit region is its label, so a frame on the
            // link itself is drawn but not tappable (#326).
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count == 1 ? "Updates, 1 title" : "Updates, \(count) titles")
        .accessibilityHint("Opens Updates")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("libraryUpdatesEntry")
    }

    private func collectionTabChip(id: String, title: String, count: Int) -> some View {
        let isSelected = selectedCollectionId == id
        return Button {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.18)) {
                selectedCollectionId = id
            }
        } label: {
            HStack(spacing: 5) {
                Text(title)
                    .font(.subheadline.weight(isSelected ? .semibold : .medium))
                // Full ink: at 60% opacity the caption-size count fell to ~3:1 contrast.
                Text("(\(count))")
                    .font(.caption.weight(isSelected ? .bold : .regular))
            }
            .foregroundStyle(isSelected ? Ink.background : Ink.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(isSelected ? Ink.primary : Ink.surface)
            )
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? Color.clear : Ink.hairline, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .frame(minHeight: 44)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
    }

    /// The navigator's request, while this instance answers it and the Work is still saved.
    private var notifiedWork: Binding<WorkNavigator.Request?> {
        Binding(
            get: {
                guard opensNotifiedWorks, let request = workNavigator.request,
                      notifiedManga(request.work) != nil else { return nil }
                return request
            },
            set: {
                // #519: a nil written here while a detail page is up could pop it.
                NavigationDiagnostics.note("library notifiedWork set nil=\($0 == nil)")
                if $0 == nil, opensNotifiedWorks { workNavigator.requestedWork = nil }
            }
        )
    }

    /// Whether the notified Work is still saved, through the same summaries Updates shows.
    private func notifiedManga(_ workId: WorkID) -> Manga? {
        LibraryUpdatesPresentation.summaries(
            works: works, library: library, history: history,
            updates: updates, registry: registry
        ).first { $0.id == workId }?.displayManga
    }

    /// Works with newly discovered chapters: what Updates lists.
    private var updatedWorkCount: Int {
        LibraryUpdatesPresentation.summaries(
            works: works, library: library, history: history,
            updates: updates
        ).filter { $0.newlyDiscoveredCount > 0 }.count
    }

    /// The saved card's Work, for the mute control (notification-actions Amendment 1 item 4).
    /// Keyed the way `LibraryUpdatesPresentation` keys a saved item, legacy MangaDex included.
    /// Local is never on an update surface, so it has none.
    private func workID(for item: LibraryItem) -> WorkID? {
        let sourceId = item.sourceId ?? LegacySourceID.unattributed
        guard sourceId != LocalSource.sourceID else { return nil }
        return works.workId(for: ListingKey(sourceId: sourceId, mangaId: item.id))
    }

    private func mutedValue(for item: LibraryItem) -> String {
        guard let workID = workID(for: item), updates.state(for: workID)?.isMuted == true else { return "" }
        return "Muted"
    }

    private var displayedLibraryItems: [LibraryItem] {
        let dates = sort == .lastRead ? history.lastReadDates() : [:]
        return LibraryArrangement(query: query, sort: sort, unreadOnly: unreadOnly).apply(
            to: library.items(in: selectedCollectionId),
            otherTitles: { savedWork(for: $0)?.knownTitles ?? [] },
            unread: { history.unreadCount(for: $0) },
            // Any Listing of the Work: a title saved from one Source may be read through another.
            lastRead: { item in
                let own = ListingKey(sourceId: item.sourceId ?? LegacySourceID.unattributed, mangaId: item.id)
                return (savedWork(for: item)?.listings ?? [own]).compactMap { dates[$0] }.max()
            }
        )
    }

    private func savedWork(for item: LibraryItem) -> Work? {
        works.workId(for: ListingKey(sourceId: item.sourceId ?? LegacySourceID.unattributed, mangaId: item.id))
            .flatMap(works.work)
    }
}

extension LibraryItem {
    /// A minimal `Manga` for navigation; the detail view refetches full data by id.
    var asManga: Manga {
        // `nil` because `LibraryItem` has no id to carry, not because one is being dropped —
        // ADR-0018's Scope excludes it deliberately (saved-but-unread items never reach the
        // taste profile). Contrast `ReadingEntry.asManga`, which does carry it.
        Manga(id: id, sourceId: sourceId ?? LegacySourceID.unattributed, title: title,
              description: "", status: "unknown", year: nil, coverURL: coverURL, malId: nil)
    }
}

#Preview {
    let works = WorkStore()
    BookmarksView()
        .environmentObject(LibraryStore())
        .environmentObject(HistoryStore())
        .environmentObject(works)
        .environmentObject(LocalImportViewModel())
        .environmentObject(UpdateStateStore(works: works))
        .environmentObject(WorkNavigator())
}
