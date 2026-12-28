//
//  MangaDetailView.swift
//  Etoki
//

import SwiftUI

struct MangaDetailView: View {
    enum OpeningPolicy { case respectPin, passedListing }

    let manga: Manga
    private let openingPolicy: OpeningPolicy
    @StateObject private var vm: MangaDetailViewModel
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var works: WorkStore
    @EnvironmentObject private var readingModes: ReadingModeStore
    @EnvironmentObject private var localMatchStore: LocalMatchStore
    @EnvironmentObject private var localDetailsStore: LocalDetailsStore
    @EnvironmentObject private var localDetails: LocalDetailsCoordinator
    @EnvironmentObject private var updates: UpdateStateStore
    @EnvironmentObject private var downloads: DownloadCenter
    @EnvironmentObject private var engine: RecommendationEngine
    @EnvironmentObject private var analytics: AnalyticsRecorder
    @EnvironmentObject private var fulfillment: FulfillmentCoordinator
    @EnvironmentObject private var workSources: WorkSourcesCoordinator
    @EnvironmentObject private var sourcePreferences: SourcePreferenceStore
    @Environment(\.dismiss) private var dismiss
    /// The graph's registry, not the singleton. They are the same object in production and
    /// different ones under a UI-test fixture, and reading the wrong one made every source
    /// lookup on this page miss.
    @EnvironmentObject private var registry: SourceRegistry
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.imageCache) private var imageCache
    @Environment(\.malDetailStore) private var malDetailStore
    @Environment(\.malDetailFetch) private var malDetailFetch
    @Environment(\.entityResolutionStore) private var entityResolutionStore
    @Environment(\.listingCountCache) private var listingCountCache
    @Environment(\.localMatchingCoordinator) private var localMatching
    @Environment(\.malEntityResolver) private var malEntityResolver
    @ScaledMetric(relativeTo: .title) private var coverWidth: CGFloat = 132
    @ScaledMetric(relativeTo: .title) private var coverHeight: CGFloat = 188
    @StateObject private var malHubRails: MALHubRailsViewModel
    @State private var showingWebPage = false
    @State private var showingLocalDeleteConfirmation = false
    @State private var localSizeText = "calculating size…"
    @State private var deletionError: String?
    @State private var showingAddSource = false
    @State private var showingDetailsEditor = false
    @State private var didAddSource = false
    @State private var removalTarget: SourceOptionPresentation?
    @State private var showingRemoveConfirmation = false
    @State private var section: DetailSection = .chapters
    @State private var showingMatchSheet = false
    @State private var showingUnmatchConfirmation = false
    @State private var unmatchError: String?
    @State private var isChoosingDownloads = false

    init(manga: Manga, registry: SourceRegistry, openingPolicy: OpeningPolicy = .respectPin) {
        self.manga = manga
        self.openingPolicy = openingPolicy
        _vm = StateObject(wrappedValue: MangaDetailViewModel(manga: manga))
        _malHubRails = StateObject(wrappedValue: MALHubRailsViewModel(registry: registry))
    }

    /// The registered source this manga came from (nil if its source was unregistered).
    private var mangaSource: MangaSource? {
        registry.source(id: manga.sourceId)
    }
    private var isLocalManga: Bool { manga.sourceId == LocalSource.sourceID }

    private var detailSectionAvailability: DetailSectionAvailability {
        DetailSectionAvailability(hasRelated: !malHubRails.related.isEmpty,
                                  hasSimilar: !malHubRails.similar.isEmpty)
    }

    @State private var mangaWebURL: URL?

    // MARK: - Source (ADR-0004)

    /// This manga's Work, once it has one. A Work is minted at a commitment point, so a
    /// title merely being browsed legitimately has none — and with no Work there are no
    /// other Listings to offer.
    private var workID: WorkID? {
        works.workId(for: ListingKey(manga))
    }

    private var confirmedLocalMatch: LocalMatchRecord? {
        guard let id = workID, let canonical = works.canonicalWorkID(id),
              let record = localMatchStore.record(for: canonical) ?? localMatchStore.record(for: id),
              record.status == .confirmed else { return nil }
        return record
    }

    private var localMatchReadingRoute: LocalMatchReadingRoute? {
        LocalMatchReadingRoute(localManga: manga, work: workID.flatMap { works.work($0) },
                               record: confirmedLocalMatch, registry: registry)
    }

    private var knownMALID: Int? { workID.flatMap { works.work($0)?.externalIds.mal } ?? foundDetails?.malID }

    // MARK: - An imported title's own details (ADR-0025 Amendment 3)

    /// The file says it first; what was looked up fills the gaps, and the reader's words win.
    private var ownDetails: LocalDetails? { isLocalManga ? localDetailsStore[manga.id] : nil }
    private var foundDetails: FoundDetails? { ownDetails?.found }
    private var shownTitle: String {
        isLocalManga ? library.item(for: ListingKey(manga))?.title ?? manga.title : manga.title
    }
    private var shownAuthors: [String] {
        if let author = ownDetails?.author { return [author] }
        return vm.authors.isEmpty ? foundDetails?.authors ?? [] : vm.authors
    }
    private var shownTags: [String] { vm.tags.isEmpty ? foundDetails?.genres ?? [] : vm.tags }
    private var shownDescription: String { vm.description.isEmpty ? foundDetails?.synopsis ?? "" : vm.description }

    private var sourcePicker: SourcePickerPresentation? {
        let candidates: [ListingCandidate]
        if let workID {
            candidates = fulfillment.candidates(for: workID)
        } else {
            candidates = [ListingCandidate(key: vm.activeListing,
                                           chapterCount: vm.chapters.isEmpty ? nil : vm.chapters.count,
                                           registrationIndex: registry.sources.firstIndex { $0.id == vm.activeListing.sourceId } ?? 0)]
        }
        return SourcePickerPresentation(
            candidates: candidates,
            current: vm.activeListing,
            names: Dictionary(uniqueKeysWithValues: registry.sources.map { ($0.id, $0.name) }))
    }

    /// Opens the page on the Listing the reader pinned, if they pinned one.
    ///
    /// Only a **pin** redirects, never the ranking. Arriving here means tapping a specific
    /// card, and silently serving a different source's chapters than the one just tapped
    /// would be surprising. A pin is the reader having said otherwise, on this title, on
    /// purpose (ADR-0004 Amendment 1).
    private func applyPinnedSource() {
        // Bind the view model to the graph's registry first. It has no source until this
        // runs: `init` happens before the environment exists, and the singleton it used to
        // reach there was right in production and wrong under a fixture — the failure mode
        // was a detail page that could not load its chapters.
        vm.adopt(registry: registry, savedChapters: { downloads.knownChapters(of: $0) })
        // Amendment 6: Local stays Local, and Read on opens the exact confirmed copy.
        // Neither route changes the pin used by ordinary remote detail openings.
        guard !isLocalManga, openingPolicy == .respectPin,
              let workID,
              let pinned = sourcePreferences.choice(for: workID),
              pinned != vm.activeListing,
              registry.source(id: pinned.sourceId) != nil else { return }
        vm.retarget(to: pinned, using: registry)
    }

    /// Counts the Work's uncounted Listings in the background, so the picker can say how
    /// many chapters each has. Runs on the detail page and nowhere else: counting the whole
    /// library eagerly is the strategy ADR-0004 rejects.
    private func reconcileListingCounts() async {
        guard let workID else { return }
        await fulfillment.reconcile(workID)
    }

    private func reconcileAfterAdd() {
        guard didAddSource else { return }
        didAddSource = false
        Task { @MainActor in
            guard let workID = works.workId(for: ListingKey(manga)) else { return }
            await fulfillment.reconcile(workID)
            guard sourcePreferences.choice(for: workID) == nil,
                  let chosen = fulfillment.chosenListing(for: workID),
                  chosen != vm.activeListing else { return }
            vm.retarget(to: chosen, using: registry)
            vm.load()
        }
    }

    private func removeSource(_ key: ListingKey, keepingReadState: Bool) {
        guard let workID else { return }
        let wasActive = vm.activeListing == key
        let wasPinned = sourcePreferences.choice(for: workID) == key
        Task { @MainActor in
            guard case .removed = await workSources.remove(key, from: workID,
                                                            keepingReadState: keepingReadState) else { return }
            await fulfillment.reconcile(workID)
            if wasActive || wasPinned, let replacement = fulfillment.chosenListing(for: workID) {
                vm.retarget(to: replacement, using: registry)
            }
            // Re-render the chapter rows even when the removed Listing was not active:
            // their Work-wide read marks may have lost a retired Listing's contribution.
            await vm.loadAsync()
        }
    }

    /// The stamp. A remote title always gets the menu, because "Add a Source…" lives there
    /// even with one Listing; a local title keeps the plain stamp.
    @ViewBuilder
    private var sourceControl: some View {
        if !isLocalManga, let sourcePicker {
            SourcePickerStamp(
                presentation: sourcePicker,
                isPinned: workID.map { sourcePreferences.choice(for: $0) != nil } ?? false,
                select: { listing in
                    guard let workID else { return }
                    sourcePreferences.choose(listing, for: workID)
                    vm.retarget(to: listing, using: registry)
                    vm.load()
                },
                useBestAvailable: {
                    guard let workID else { return }
                    sourcePreferences.clearChoice(for: workID)
                    if let best = fulfillment.chosenListing(for: workID) {
                        vm.retarget(to: best, using: registry)
                        vm.load()
                    }
                },
                addSource: { showingAddSource = true },
                removeSource: { key in
                    removalTarget = sourcePicker.rows.first { $0.key == key }
                    showingRemoveConfirmation = true
                })
        } else {
            SourceStamp(name: mangaSource?.name ?? manga.sourceId)
        }
    }

    private func clearNewlyDiscovered() {
        guard let workId = works.workId(for: ListingKey(manga)) else { return }
        updates.clearNewlyDiscovered(workId: workId)
    }

    /// Whether this title has been *refused* a catalog match, so the empty "More Like This"
    /// section can say why instead of disappearing.
    ///
    /// Nil-safe by design, and both nils mean "say nothing": a title with no Work has never
    /// been committed to (read, saved, rated — ADR-0007), so the drain has not tried and
    /// there is no answer to report. Inferring it from the source instead would be guessing,
    /// against this area's standing precision bias (`MALTitleMatcher`, ADR-0005).
    private var isUnmatchable: Bool {
        guard let id = works.workId(for: ListingKey(manga)),
              let work = works.work(id) else { return false }
        return engine.isUnmatchable(work)
    }

    /// This manga's source when it can browse by genre — otherwise nil, so the genre
    /// chips render as plain, non-tappable metadata.
    private var tagBrowseSource: MangaSource? {
        guard let mangaSource, mangaSource.supportsTagBrowse else { return nil }
        return mangaSource
    }

    private var otherNames: [String] { OtherNames.list(manga.altTitles, title: manga.title) }

    var body: some View {
        // #519: "detail body" means the push started; appear then disappear means it was popped.
        // A view body takes `let _ =`, not `_ =`.
        // swiftlint:disable:next redundant_discardable_let
        let _ = NavigationDiagnostics.note("detail body id=\(manga.id) title=\(manga.title)")
        ScrollView {
            VStack(alignment: .leading, spacing: Gutter.section) {
                hero
                if isLocalManga { localMetadataSection }
                actionRow
                if !shownTags.isEmpty { tags }
                if !shownDescription.isEmpty || vm.isLoading { SynopsisSection(raw: shownDescription) }
                if !otherNames.isEmpty { OtherNamesSection(names: otherNames) }
                if detailSectionAvailability.showsPicker {
                    // Bound to the resolved value, so the control never holds a segment
                    // it no longer offers (design §3).
                    DetailSectionPicker(
                        section: Binding(get: { detailSectionAvailability.resolve(section) },
                                         set: { section = $0 }),
                        availability: detailSectionAvailability)
                }
                switch detailSectionAvailability.resolve(section) {
                case .chapters:
                    chaptersPane
                    if malHubRails.related.isEmpty && malHubRails.similar.isEmpty && isUnmatchable {
                        // The empty section explains itself rather than vanishing (ADR-0005's
                        // first implied requirement). With no rail there is no picker, so this
                        // ends the Chapters pane, where More Like This would have been (§5.2).
                        UnmatchedTitleNotice()
                    }
                case .related: relatedPane
                case .similar: moreLikeThisPane
                }
            }
            .padding(.bottom, 40)
        }
        .background(Ink.background)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            NavigationDiagnostics.note("detail appear id=\(manga.id)")
            applyPinnedSource()
            vm.load()
        }
        .onDisappear { NavigationDiagnostics.note("detail disappear id=\(manga.id)") }
        .task { await reconcileListingCounts() }
        .task { await loadLocalSize() }
        .task { mangaWebURL = try? await mangaSource?.webURL(forManga: manga.id) }
        // The Work's own id, so a matched file or server title keeps its rails: neither may be
        // looked up by name.
        .task(id: knownMALID) {
            await malHubRails.load(for: manga.identified(malId: knownMALID), detailStore: malDetailStore,
                                   fetchDetail: malDetailFetch, entityStore: entityResolutionStore)
        }
        .task { clearNewlyDiscovered() }
        .sheet(isPresented: $showingAddSource, onDismiss: reconcileAfterAdd) {
            AddSourceSheet(manga: manga,
                           registry: registry,
                           works: works,
                           coordinator: workSources,
                           listingCountCache: listingCountCache,
                           onAdded: { didAddSource = true })
        }
        .sheet(isPresented: $showingDetailsEditor) {
            LocalDetailsEditor(mangaID: manga.id, title: shownTitle,
                               author: ownDetails?.author ?? vm.authors.joined(separator: ", "))
        }
        .sheet(isPresented: $showingMatchSheet) {
            if let workID, let work = works.work(workID) {
                LocalMatchSheet(workID: workID, work: work,
                                resolver: malEntityResolver, coordinator: localMatching)
            }
        }
        .confirmationDialog("Unmatch this title?", isPresented: $showingUnmatchConfirmation,
                            titleVisibility: .visible) {
            Button("Unmatch", role: .destructive) {
                guard let workID else { return }
                let wrong = confirmedLocalMatch?.malID
                if let error = localMatching?.unmatch(workID: workID) { unmatchError = error; return }
                if let wrong { Task { await localDetails.reject(wrong, for: manga.id) } }
            }
            .accessibilityIdentifier("unmatchLocalTitleConfirm")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(unmatchConfirmationMessage)
        }
        .alert("Couldn't unmatch this title", isPresented: Binding(
            get: { unmatchError != nil }, set: { if !$0 { unmatchError = nil } }
        )) {
            Button("OK", role: .cancel) { unmatchError = nil }
        } message: { Text(unmatchError ?? "") }
        .alert("Remove \(removalTarget?.name ?? "Source") from this title?",
               isPresented: $showingRemoveConfirmation) {
            Button("It's the same title, I don't want this copy") {
                if let key = removalTarget?.key { removeSource(key, keepingReadState: true) }
                removalTarget = nil
            }
            .accessibilityIdentifier("removeSourceSameTitle")
            Button("It's a different title") {
                if let key = removalTarget?.key { removeSource(key, keepingReadState: false) }
                removalTarget = nil
            }
            .accessibilityIdentifier("removeSourceDifferentTitle")
            Button("Cancel", role: .cancel) { removalTarget = nil }
        } message: {
            Text("It's the same title: keeps what you read on it. It's a different title: what you read on it no longer counts here.")
        }
        .onChange(of: vm.chapters) { _, chapters in
            if !vm.isShowingSavedChapters { downloads.noteChapters(chapters, of: vm.activeListing) }
        }
        .navigationDestination(isPresented: $isChoosingDownloads) {
            ChapterListView(manga: vm.readerManga, chapters: vm.chapters, startsSelecting: true)
        }
        .onChange(of: vm.readingModeHint) { _, hint in
            // Never mints, like the tags above: a hint for an unread title is staged until
            // the first read (ADR-0026 Amendment 1). Keyed by the Listing that answered.
            readingModes.noteSourceHint(hint, for: vm.activeListing)
        }
        .onChange(of: vm.detailTags) { _, tags in
            // Ungated: every source has tags, and this is what makes non-MangaDex
            // reading count (ADR-0007 slice 3). Never mints — see `noteListingTags`.
            // `LocalDetailsCoordinator` does this for imported titles, without a page visit.
            guard !isLocalManga else { return }
            works.noteListingTags(tags, for: manga)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let url = mangaWebURL {
                    Button {
                        showingWebPage = true
                    } label: {
                        Image(systemName: "safari")
                    }
                    .accessibilityLabel("Open on \(mangaSource?.name ?? "web")")
                    .sheet(isPresented: $showingWebPage) {
                        SafariView(url: url)
                            .ignoresSafeArea()
                    }
                }
            }
        }
        .alert("Delete \(manga.title) from this device?", isPresented: $showingLocalDeleteConfirmation) {
            Button("Delete from Device", role: .destructive) {
                guard let local = mangaSource as? LocalSource else { return }
                Task {
                    do {
                        try await LocalLibraryDeletion(local: local.store, library: library, works: works, details: localDetailsStore)
                            .delete(itemId: manga.id)
                        dismiss()
                    } catch {
                        deletionError = error.localizedDescription
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The imported file (\(formattedLocalSize)) is removed from Etoki and can't be recovered. Reading history is kept.")
        }
        .alert("Couldn't delete from device", isPresented: Binding(
            get: { deletionError != nil }, set: { if !$0 { deletionError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(deletionError ?? "The imported file could not be removed.")
        }
    }

    private var localMetadataSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Metadata and sync").font(.inkDisplay(21))
            if let record = confirmedLocalMatch {
                Text("Matched to \(record.providerTitle ?? "MAL title")")
                if let malID = record.malID { Text("MAL ID: \(String(malID))").font(.caption.monospaced()) }
                if let aniListID = record.aniListID {
                    Text("AniList ID: \(String(aniListID))").font(.caption.monospaced())
                }
                if let key = record.remoteListing,
                   let sourceName = registry.source(id: key.sourceId)?.name {
                    Text("Reading source: \(sourceName)")
                }
                if let route = localMatchReadingRoute {
                    NavigationLink {
                        // Recheck the observed stores and registry at navigation time too.
                        if let current = localMatchReadingRoute, current.manga == route.manga {
                            MangaDetailView(manga: current.manga, registry: registry, openingPolicy: .passedListing)
                        } else {
                            UnavailableSourceView()
                        }
                    } label: {
                        Text("Read on \(route.sourceName)")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Read on \(route.sourceName)")
                    .accessibilityIdentifier("localMatchReadOnSource")
                }
                Button { showingMatchSheet = true } label: {
                    Text("Change match…").frame(minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("changeLocalMatch")
                Button(role: .destructive) { showingUnmatchConfirmation = true } label: {
                    Text("Unmatch").frame(minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("unmatchLocalTitle")
            } else if let foundDetails, let workID {
                LocalFoundDetailsView(found: foundDetails, mangaID: manga.id, workID: workID)
            } else {
                Text("Not matched")
                if localDetails.searching.contains(manga.id) {
                    ProgressView("Looking for details…")
                } else {
                    Text(ownDetails?.searchedFor == nil
                         ? "Find this title in your services to add metadata and sync reading progress. Etoki will ask before linking it."
                         : "No clear match was found. Check the title and author, or choose the match yourself.")
                        .foregroundStyle(Ink.primary)
                }
                Button { showingMatchSheet = true } label: {
                    Text("Match…").frame(minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("matchLocalTitle")
            }
            Button { showingDetailsEditor = true } label: {
                Text("Edit title and author…").frame(minHeight: 44, alignment: .leading)
            }
            .accessibilityIdentifier("editLocalDetails")
        }
        .padding(.horizontal, Gutter.page)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("localMetadataSection")
    }

    private var unmatchConfirmationMessage: String {
        LocalMatchViewModel.unmatchConfirmationMessage(for: confirmedLocalMatch)
    }

    // MARK: Hero — cover plate on flat paper: title, authors, metadata stamps.

    private var hero: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: 16))

        return layout {
            LiftableCover(manga: manga,
                          serving: vm.activeListing,
                          size: CGSize(width: min(coverWidth, 198), height: min(coverHeight, 282)),
                          spineOnRight: readingModes.effectiveMode(for: workID, listing: vm.activeListing)
                              == .rightToLeft)

            VStack(alignment: .leading, spacing: 8) {
                Text(shownTitle)
                    .font(.inkDisplay(26))
                    .foregroundStyle(Ink.primary)
                    .fixedSize(horizontal: false, vertical: true)

                if !shownAuthors.isEmpty {
                    Text(shownAuthors.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)
                        .lineLimit(2)
                }

                // Source first — "where is this from" leads the stamp row.
                // The scroll area escapes the trailing page margin so chips run
                // to the screen edge, matching the genre row below.
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        sourceControl
                        if let year = manga.year {
                            InkStamp(text: String(year))
                        }
                        InkStamp(text: manga.status.capitalized)
                        if let rating = vm.contentRating, !rating.isEmpty {
                            InkStamp(text: rating.capitalized)
                        }
                    }
                    .padding(.trailing, Gutter.page)
                }
                .padding(.trailing, -Gutter.page)
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Gutter.page)
        .padding(.top, 12)
    }

    // MARK: Actions — one primary (Continue), one compact library toggle.

    @ViewBuilder private var actionRow: some View {
        let listingIds = Set((workID.flatMap { works.work($0)?.listings.map(\.mangaId) } ?? [])
            + [manga.id, vm.activeListing.mangaId])
        let entry = history.latestEntry(forMangaIds: listingIds)
        let action = resumeAction(entry: entry, chapters: vm.chapters) { history.isRead($0, in: vm.readerManga) }
        HStack(spacing: 10) {
            if let action {
                continueLink(action, progress: continueProgress(action: action, entry: entry))
                libraryToggle
            } else if vm.isLoading {
                // Chapters still loading — placeholder keeps the layout stable.
                HStack(spacing: 8) {
                    ProgressView().tint(Ink.seal)
                    Text("Start Reading")
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(Ink.tertiary)
                .background(RoundedRectangle(cornerRadius: 12).fill(Ink.sealSoft.opacity(0.5)))
                // Issue #109. This is a placeholder holding the layout still, not the
                // button — it is not tappable and there is nothing yet to start. Speaking
                // the drawn "Start Reading" would announce a control that is not there,
                // which is worse than silence because it is wrong.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Loading chapters")
                libraryToggle
            } else {
                // No readable chapters — the library toggle gets its words back.
                let inLibrary = library.contains(manga)
                let assignedIds = library.collectionIds(for: manga)
                Menu {
                    Section {
                        Button {
                            if isLocalManga { showingLocalDeleteConfirmation = true } else {
                                withAnimation(.snappy(duration: 0.2)) { library.toggle(manga) }
                            }
                        } label: {
                            Label(
                                isLocalManga ? "Delete from Device" : (inLibrary ? "Remove from Library" : "Quick Add to Library"),
                                systemImage: isLocalManga || inLibrary ? "trash" : "bookmark"
                            )
                        }
                    }
                    Section("Collections") {
                        ForEach(library.enabledCollections) { collection in
                            let isInCollection = assignedIds.contains(collection.id)
                            Button {
                                withAnimation(.snappy(duration: 0.2)) {
                                    library.toggleCollection(for: manga, collectionId: collection.id)
                                }
                            } label: {
                                Label(
                                    collection.name,
                                    systemImage: isInCollection ? "checkmark.square.fill" : "square"
                                )
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: inLibrary ? "bookmark.fill" : "bookmark")
                        Text(inLibrary ? "In Library" : "Add to Library")
                        Image(systemName: "chevron.down")
                            .font(.caption)
                            .opacity(0.7)
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundStyle(inLibrary ? Ink.seal : Color.white)
                    .background(RoundedRectangle(cornerRadius: 12).fill(inLibrary ? Ink.sealSoft : Ink.seal))
                } primaryAction: {
                            if isLocalManga { showingLocalDeleteConfirmation = true } else {
                                withAnimation(.snappy(duration: 0.2)) { library.toggle(manga) }
                            }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Gutter.page)
    }

    private func continueLink(_ action: ResumeAction, progress: Double?) -> some View {
        NavigationLink {
            if let source = downloads.readerSource(for: vm.readerManga) {
                ReaderView(manga: vm.readerManga, chapter: action.chapter,
                           source: source,
                           imageCache: imageCache,
                           initialPosition: action.startPosition, chapters: vm.chapters)
            } else {
                UnavailableSourceView()
            }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Ink.sealFill)

                // A thin ink-fill rule showing how far into the chapter you are.
                if let progress {
                    GeometryReader { geo in
                        Rectangle()
                            .fill(Color.white.opacity(0.18))
                            .overlay(alignment: .leading) {
                                Rectangle()
                                    .fill(Color.white.opacity(0.9))
                                    .frame(width: geo.size.width * progress)
                            }
                            .frame(height: 2)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }

                // Centered label with a start marker; the page stamp rides inline.
                HStack(spacing: 7) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 12, weight: .semibold))
                    Text(action.label)
                        .lineLimit(1)
                    // The page only: a stamp reading "p.4·62%" tells the reader nothing
                    // they can act on, and the hairline fill already carries the fraction.
                    if case .cont(_, let position) = action {
                        Text("· p.\(position.page + 1)")
                            .font(.inkMeta(11, weight: .semibold))
                            .opacity(0.85)
                    }
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16)
            }
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    private var libraryToggle: some View {
        let inLibrary = library.contains(manga)
        let assignedIds = library.collectionIds(for: manga)

        return Menu {
            Section {
                Button {
                    if isLocalManga { showingLocalDeleteConfirmation = true } else {
                        withAnimation(.snappy(duration: 0.2)) { library.toggle(manga) }
                    }
                } label: {
                    Label(
                        isLocalManga ? "Delete from Device" : (inLibrary ? "Remove from Library" : "Quick Add to Library"),
                        systemImage: isLocalManga || inLibrary ? "trash" : "bookmark"
                    )
                }
            }
            Section("Collections") {
                ForEach(library.enabledCollections) { collection in
                    let isInCollection = assignedIds.contains(collection.id)
                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            library.toggleCollection(for: manga, collectionId: collection.id)
                        }
                    } label: {
                        Label(
                            collection.name,
                            systemImage: isInCollection ? "checkmark.square.fill" : "square"
                        )
                    }
                }
            }
        } label: {
            Image(systemName: inLibrary ? "bookmark.fill" : "bookmark")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Ink.seal)
                .frame(width: 50, height: 50)
                .background(RoundedRectangle(cornerRadius: 12).fill(inLibrary ? Ink.sealSoft : Ink.surface))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(inLibrary ? Ink.seal : Ink.hairline, lineWidth: inLibrary ? 1.5 : 1)
                )
        } primaryAction: {
            if isLocalManga { showingLocalDeleteConfirmation = true } else {
                withAnimation(.snappy(duration: 0.2)) { library.toggle(manga) }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isLocalManga ? "Delete from Device" : (inLibrary ? "Manage Library Collections" : "Add to Library"))
    }

    private var formattedLocalSize: String {
        localSizeText
    }

    private func loadLocalSize() async {
        guard isLocalManga, let source = mangaSource as? LocalSource else { return }
        let megabytes = Double(await source.store.itemSize(itemId: manga.id)) / 1_048_576
        localSizeText = String(format: "%.1f MB", megabytes)
    }

    // MARK: Tags

    private var tags: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(shownTags, id: \.self) { tag in
                    if let source = tagBrowseSource {
                        NavigationLink {
                            CategoryGridView(title: tag, pagedFetch: { limit, offset in
                                try await source.mangaByTag(tag: tag, limit: limit, offset: offset)
                            })
                        } label: {
                            chip(tag, interactive: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Browse \(tag)")
                    } else {
                        chip(tag, interactive: false)
                    }
                }
            }
            .padding(.horizontal, Gutter.page)
        }
    }

    /// A single genre chip. Interactive chips (source supports tag browse) read as
    /// tappable in full ink; plain chips are gray metadata.
    @ViewBuilder
    private func chip(_ tag: String, interactive: Bool) -> some View {
        Text(tag)
            .font(.inkMeta(10, weight: .medium))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(interactive ? Ink.primary : Ink.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(Ink.surface))
            .overlay(Capsule().strokeBorder(Ink.hairline, lineWidth: 1))
    }

    private var relatedPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            InkSectionHeader("Related", detail: "From MyAnimeList")
            MALHubCandidateRail(candidates: malHubRails.related, detailManga: manga)
        }
        .accessibilityIdentifier("relatedSection")
    }

    private var moreLikeThisPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            InkSectionHeader("More Like This")
            MALHubCandidateRail(candidates: malHubRails.similar, detailManga: manga) { candidate, opened, _ in
                analytics.mltOpened(from: manga, to: opened, toMALID: candidate.malId)
            }
        }
        .accessibilityIdentifier("moreLikeThisSection")
    }

    // MARK: Chapters

    private var chaptersHeader: some View {
        InkSectionHeader("Chapters", detail: "\(vm.chapters.count) available")
    }

    private var downloadMenu: some View {
        DownloadMenu(manga: vm.readerManga, chapters: vm.chapters) { isChoosingDownloads = true }
    }

    /// Chapters saved from this title's other Sources. Offered, never swapped in: the translation and
    /// the page count can differ (ADR-0034).
    private var savedElsewhere: [SavedTitle] {
        guard let listings = workID.flatMap({ works.work($0)?.listings }) else { return [] }
        let others = Set(listings).subtracting([vm.activeListing])
        return downloads.savedTitles.filter { others.contains($0.listing) }
    }

    private func savedElsewhereRow(_ title: SavedTitle) -> some View {
        NavigationLink {
            DownloadedTitlePage(listing: title.listing)
        } label: {
            HStack {
                let count = DownloadWording.chapters(downloads.savedChapters(of: title.listing).count)
                Text(title.sourceName.isEmpty ? "\(count) saved from another source" : "\(count) saved from \(title.sourceName)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Ink.seal)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Ink.tertiary)
            }
            .padding(.horizontal, Gutter.page)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var chaptersPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            // One header whose layout changes. `ViewThatFits` measures two copies, and the
            // accessibility audit then finds text that does not follow the text size.
            let stacks = dynamicTypeSize.isAccessibilitySize
            let layout = stacks ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                                : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
            layout {
                chaptersHeader
                downloadMenu.padding(.leading, stacks ? Gutter.page : 0)
            }
            .padding(.trailing, Gutter.page)
            if vm.isShowingSavedChapters {
                InkNotice("Etoki couldn't reach the source, so this is the chapter list from your last download.")
                    .padding(.horizontal, Gutter.page)
                    .accessibilityIdentifier("savedChaptersNotice")
            }
            ForEach(savedElsewhere, id: \.listing) { title in savedElsewhereRow(title) }

            if !vm.chapters.isEmpty {
                Label("Press and hold a chapter for more actions", systemImage: "hand.tap")
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .padding(.horizontal, Gutter.page)
            }

            if let error = vm.errorMessage, vm.chapters.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    InkNotice("Chapters couldn't load. \(error)")
                    Button("Try Chapters Again", action: vm.load)
                        .font(.subheadline.bold())
                        .foregroundStyle(Ink.seal)
                        .frame(minHeight: 44)
                }
                .padding(.horizontal, Gutter.page)
            } else if vm.chapters.isEmpty {
                Text(vm.isLoading ? "Loading chapters…" : (MangaDetailViewModel.emptyChaptersText(
                    source: registry.source(id: vm.activeListing.sourceId), isLoading: false,
                    hasChapters: false) ?? "No chapters yet."))
                    .font(.footnote)
                    .foregroundStyle(Ink.tertiary)
                    .padding(.horizontal, Gutter.page)
            } else {
                VStack(spacing: 0) {
                    ForEach(chapterPreview(vm.chapters, limit: 5)) { chapter in
                        NavigationLink {
                            // The row advertises a saved position (ChapterRow's resume marker),
                            // so tapping it has to honour one — ADR-0014 decision 11.
                            if let source = downloads.readerSource(for: vm.readerManga) {
                                ReaderView(manga: vm.readerManga, chapter: chapter,
                                           source: source,
                                           imageCache: imageCache,
                                           initialPosition: history.entry(for: chapter, in: vm.readerManga)?.position,
                                           chapters: vm.chapters)
                            } else {
                                UnavailableSourceView()
                            }
                        } label: {
                            ChapterRow(chapter: chapter, manga: vm.readerManga)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            let read = history.isRead(chapter, in: vm.readerManga)
                            Button {
                                history.toggleRead(manga: vm.readerManga, chapter: chapter)
                            } label: {
                                Label(read ? "Mark as unread" : "Mark as read",
                                      systemImage: read ? "circle" : "checkmark.circle")
                            }

                            Button {
                                let sorted = sortChapters(vm.chapters, descending: true)
                                if let idx = sorted.firstIndex(where: { $0.id == chapter.id }) {
                                    history.markRead(manga: vm.readerManga, chapters: Array(sorted[idx...]))
                                }
                            } label: {
                                Label("Mark all below as read", systemImage: "arrow.down.to.line")
                            }
                            ChapterDownloadButtons(chapter: chapter, manga: vm.readerManga, chapters: vm.chapters)
                        }
                        .downloadAccessibilityAction(for: chapter, of: vm.readerManga, in: vm.chapters, with: downloads)
                        .accessibilityAction(named: history.isRead(chapter, in: vm.readerManga)
                                             ? "Mark as unread" : "Mark as read") {
                            history.toggleRead(manga: vm.readerManga, chapter: chapter)
                        }
                        .accessibilityAction(named: "Mark this and all below as read") {
                            let sorted = sortChapters(vm.chapters, descending: true)
                            guard let index = sorted.firstIndex(where: { $0.id == chapter.id }) else {
                                return
                            }
                            history.markRead(manga: vm.readerManga, chapters: Array(sorted[index...]))
                        }
                        Divider().overlay(Ink.hairline)
                            .padding(.leading, Gutter.page)
                    }

                    if vm.chapters.count > 5 {
                        NavigationLink {
                            ChapterListView(manga: vm.readerManga, chapters: vm.chapters)
                        } label: {
                            HStack {
                                Text("Show all \(vm.chapters.count) chapters")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Ink.seal)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Ink.tertiary)
                            }
                            .padding(.horizontal, Gutter.page)
                            .padding(.vertical, 16)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("showAllChaptersButton")
                    }
                }
            }
        }
    }

}

private extension ResumeAction {
    var chapter: Chapter {
        switch self {
        case .start(let c), .next(let c), .cont(let c, _), .reread(let c): return c
        }
    }
    var startPosition: ReadingPosition {
        switch self {
        case .start, .next, .reread: return ReadingPosition(page: 0)
        case .cont(_, let position): return position
        }
    }
    var label: String {
        switch self {
        case .start:                 return "Start Reading"
        case .cont(let c, _):        return "Continue · Ch \(c.number)"
        case .next(let c):           return "Start Ch \(c.number)"
        case .reread(let c):         return "Read Again · Ch \(c.number)"
        }
    }
}
