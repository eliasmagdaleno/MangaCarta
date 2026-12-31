//
//  UpdatesView.swift
//  Etoki
//
//  The Updates destination (spec 2026-11-09): newly discovered chapters, by the local day
//  of each Work's newest discovery, then by Work. Home's "View all", Library's Updates chip
//  and a tapped new-chapter notification all open it.
//

import SwiftUI

/// Reads the graph's registry and fulfillment coordinator from the environment and hands
/// them to the screen, whose `@StateObject` loader is built in `init` — before the
/// environment exists (the same reason as `HomeView`).
///
/// `focusedWork` is the Work a tapped notification named: the screen scrolls it into view and
/// marks it, and opens nothing. The reader chooses the detail page or a chapter (ADR-0021;
/// spec owner decision 2).
struct UpdatesView: View {
    var focusedWork: WorkID?
    var origin: WorkNavigator.Origin = .notification

    @EnvironmentObject private var registry: SourceRegistry
    @EnvironmentObject private var fulfillment: FulfillmentCoordinator

    var body: some View {
        UpdatesScreen(registry: registry, fulfillment: fulfillment, focusedWork: focusedWork, origin: origin)
    }
}

private struct UpdatesScreen: View {
    @ObservedObject private var registry: SourceRegistry
    @StateObject private var loader: UpdatesChapterLoader

    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var works: WorkStore
    @EnvironmentObject private var updates: UpdateStateStore
    @Environment(\.selectAppTab) private var selectAppTab
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Works the reader collapsed. Groups start expanded; collapsing one stops it fetching.
    @State private var collapsed: Set<WorkID> = []
    /// VoiceOver lands on the focused Work's header, not on the screen's first element.
    @AccessibilityFocusState private var voiceOverFocus: WorkID?
    /// The Work already revealed. The screen appears again on the way back from a title's page,
    /// and must then keep the reader's place.
    @State private var revealedWork: WorkID?
    /// The Work kept in view while the list is still growing; `nil` once the reader has done
    /// anything. A scroll aims at the list's height at that moment, so for a Work near the end,
    /// chapters loading afterwards would leave its last rows behind the tab bar.
    @State private var followedWork: WorkID?

    private let focusedWork: WorkID?
    private let origin: WorkNavigator.Origin

    init(registry: SourceRegistry, fulfillment: FulfillmentCoordinator, focusedWork: WorkID?, origin: WorkNavigator.Origin) {
        self.focusedWork = focusedWork
        self.origin = origin
        _registry = ObservedObject(wrappedValue: registry)
        _loader = StateObject(wrappedValue: UpdatesChapterLoader(
            resolve: UpdatesChapterLoader.live(registry: registry, fulfillment: fulfillment)))
    }

    var body: some View {
        let summaries = LibraryUpdatesPresentation.summaries(
            works: works, library: library, history: history, updates: updates, registry: registry)
        let timeline = UpdatesTimeline(summaries: summaries, updates: updates)

        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Gutter.section) {
                    if library.items.isEmpty {
                        noSavedWorks
                    } else {
                        UpdatesScreenHeader(
                            newChapterCount: timeline.newChapterCount,
                            lastChecked: summaries.compactMap(\.lastSuccessfulCheck).max(),
                            isRefreshing: library.isRefreshing,
                            refresh: { Task { await refresh() } },
                            markAllSeen: { markAllSeen(timeline) })

                        let recovery = Set(summaries.flatMap(\.recoverySummaries)).sorted()
                        if !recovery.isEmpty {
                            InkNotice("Couldn't check \(recovery.joined(separator: ", ")). Pull to refresh to try again.")
                                .padding(.horizontal, Gutter.page)
                                .accessibilityIdentifier("updatesRecoveryNotice")
                        }

                        if timeline.isEmpty {
                            if summaries.contains(where: { $0.lastSuccessfulCheck != nil }) { upToDate } else { notChecked }
                        } else {
                            ForEach(timeline.sections) { section in
                                daySection(section)
                            }
                        }
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 32)
            }
            // Unanimated: the navigation bar's inset is still 0 here, and an animated scroll keeps
            // the offset it aimed for then, which leaves the Work under the bar.
            .onAppear {
                if revealedWork != focusedWork { reveal(focusedWork, with: proxy, animated: false) }
            }
            // Again once the push has settled: sections below the screen are measured lazily, so
            // for a Work near the end of the list the first scroll stops short. Before the reader
            // can have scrolled. Later growth is `followedWork`'s job, on iOS 18.
            .task {
                guard let focusedWork, revealedWork != focusedWork else { return }
                revealedWork = focusedWork
                followedWork = focusedWork
                do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
                guard followedWork == focusedWork else { return }
                reveal(focusedWork, with: proxy, animated: true)
            }
            .modifier(ListGrowthObserver(
                isActive: followedWork != nil,
                grew: { follow(with: proxy) },
                readerScrolled: { followedWork = nil }))
            .onDisappear { followedWork = nil }
            // A second notification tapped while the screen is up moves the focus to its Work.
            .onChange(of: focusedWork) { _, workId in
                revealedWork = workId
                followedWork = workId
                reveal(workId, with: proxy, animated: true)
            }
        }
        .background(Ink.background)
        .refreshable { await refresh() }
        .navigationTitle("Updates")
        .navigationBarTitleDisplayMode(.large)
        .accessibilityIdentifier("updatesScreen")
    }

    // MARK: Sections

    private func daySection(_ section: UpdatesTimeline.DaySection) -> some View {
        VStack(alignment: .leading, spacing: Gutter.rail) {
            InkSectionHeader(section.title)
                .accessibilityIdentifier("updatesDayHeading")
            ForEach(section.works) { group in
                UpdatesWorkGroup(
                    group: group,
                    resolution: loader.resolutions[group.id],
                    isExpanded: !collapsed.contains(group.id),
                    toggle: { toggle(group.id) },
                    request: { loader.request(group.id, displayManga: group.summary.displayManga) },
                    retry: {
                        followedWork = nil
                        loader.retry(group.id, displayManga: group.summary.displayManga)
                    },
                    markSeen: { markSeen(group) },
                    openSettings: { selectAppTab(.settings) },
                    isFocused: group.id == focusedWork,
                    origin: origin,
                    voiceOverFocus: $voiceOverFocus)
                .padding(.horizontal, Gutter.page)
                .id(group.id)
            }
        }
    }

    private var noSavedWorks: some View {
        VStack(alignment: .leading, spacing: 10) {
            InkSectionHeader("Keep your library current")
            Text("Save titles to your Library to keep their chapters current.")
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .padding(.horizontal, Gutter.page)
            HStack(spacing: 12) {
                Button("Browse Titles") { selectAppTab(.home) }
                Button("Search Titles") { selectAppTab(.search) }
            }
            .font(.subheadline.bold())
            .foregroundStyle(Ink.seal)
            .padding(.horizontal, Gutter.page)
            .frame(minHeight: 44)
        }
        .accessibilityIdentifier("updatesNoSavedWorks")
    }

    private var notChecked: some View {
        VStack(alignment: .leading, spacing: 10) {
            InkSectionHeader("Not checked yet")
            Text("New chapters will appear here once your saved titles have been checked.")
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .padding(.horizontal, Gutter.page)
            Button { Task { await refresh() } } label: {
                Text("Check now")
                    .font(.subheadline.bold())
                    .foregroundStyle(library.isRefreshing ? Ink.tertiary : Ink.seal)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(library.isRefreshing)
            .padding(.horizontal, Gutter.page)
            .accessibilityIdentifier("updatesCheckNow")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("updatesNotChecked")
    }

    private var upToDate: some View {
        VStack(alignment: .leading, spacing: 10) {
            InkSectionHeader("You’re up to date")
            Text("New chapters will appear here when saved titles are checked.")
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .padding(.horizontal, Gutter.page)
        }
        .accessibilityIdentifier("updatesUpToDate")
    }

    // MARK: Actions

    private func toggle(_ workId: WorkID) {
        followedWork = nil
        if collapsed.contains(workId) { collapsed.remove(workId) } else { collapsed.insert(workId) }
    }

    /// Scrolls the notified Work into view, then moves VoiceOver to it. A Work no longer in
    /// the inbox (seen or read since the notification) has nothing to reveal, and the screen
    /// opens at the top as usual.
    private func reveal(_ workId: WorkID?, with proxy: ScrollViewProxy, animated: Bool) {
        guard let workId else { return }
        withAnimation(animated && !reduceMotion ? .snappy : nil) {
            proxy.scrollTo(workId, anchor: .top)
        }
        voiceOverFocus = workId
    }

    /// Keeps the notified Work in view as the list grows. Leaves VoiceOver where it is, and
    /// stops once it has moved on to something else.
    private func follow(with proxy: ScrollViewProxy) {
        guard let followedWork else { return }
        if let voiceOverFocus, voiceOverFocus != followedWork {
            self.followedWork = nil
            return
        }
        proxy.scrollTo(followedWork, anchor: .top)
    }

    private func markAllSeen(_ timeline: UpdatesTimeline) {
        followedWork = nil
        timeline.markAllSeen(in: updates)
        UIAccessibility.post(notification: .announcement, argument: "All updates marked seen")
    }

    private func markSeen(_ group: UpdatesTimeline.WorkGroup) {
        followedWork = nil
        updates.clearNewlyDiscovered(workId: group.id)
        UIAccessibility.post(notification: .announcement,
                             argument: "\(group.summary.displayManga.title) marked seen")
    }

    /// The shared Library refresh seam — the same `LibraryRefreshCoordinator` pass Home and
    /// Library run — never a Source directly. Known rows stay through it; afterwards every
    /// fetched chapter list is stale and the Works still shown fetch again.
    private func refresh() async {
        guard !library.isRefreshing else { return }
        followedWork = nil
        await library.refresh()
        let summaries = LibraryUpdatesPresentation.summaries(
            works: works, library: library, history: history, updates: updates, registry: registry)
        let timeline = UpdatesTimeline(summaries: summaries, updates: updates)
        loader.invalidate(keeping: Set(timeline.workIds))
        for group in timeline.sections.flatMap(\.works) where loader.resolutions[group.id] != nil
            && !collapsed.contains(group.id) {
            loader.request(group.id, displayManga: group.summary.displayManga)
        }
        let failed = Set(summaries.flatMap(\.recoverySummaries)).sorted()
        let announcement = failed.isEmpty
            ? "Updates refreshed"
            : "Updates refreshed. Couldn't check \(failed.joined(separator: ", "))."
        UIAccessibility.post(notification: .announcement, argument: announcement)
    }
}

/// Reports the list getting taller, or the tab bar taking its space, and the reader's own
/// scrolling. Does nothing before iOS 18, which has no way to tell the reader's scroll apart.
private struct ListGrowthObserver: ViewModifier {
    let isActive: Bool
    let grew: () -> Void
    let readerScrolled: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    geometry.contentSize.height + geometry.contentInsets.bottom
                } action: { old, new in
                    if isActive, new > old { grew() }
                }
                .onScrollPhaseChange { _, phase in
                    if isActive, phase == .tracking || phase == .interacting { readerScrolled() }
                }
        } else {
            content
        }
    }
}

// MARK: - Header

private struct UpdatesScreenHeader: View {
    let newChapterCount: Int
    let lastChecked: Date?
    let isRefreshing: Bool
    let refresh: () -> Void
    let markAllSeen: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Gutter.rail))
        layout {
            VStack(alignment: .leading, spacing: 3) {
                Text(countText)
                    .font(.headline)
                    .foregroundStyle(Ink.primary)
                Text(statusText)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("updatesStatus")

            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Gutter.rail) }

            HStack(spacing: 8) {
                // The 44-point frame is on the label, inside the button, so it is the hit area
                // too; outside, the audit measured only the glyph.
                Button(action: refresh) {
                    Image(systemName: "arrow.clockwise")
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .disabled(isRefreshing)
                .accessibilityLabel(isRefreshing ? "Refreshing updates" : "Refresh updates")
                .accessibilityHint("Checks saved titles for new chapters")
                .accessibilityIdentifier("updatesScreenRefreshButton")

                Button("Mark all seen", action: markAllSeen)
                    .font(.subheadline.bold())
                    .lineLimit(1)
                    .foregroundStyle(newChapterCount == 0 ? Ink.tertiary : Ink.seal)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 12)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Ink.sealSoft)
                        .opacity(newChapterCount == 0 ? 0 : 1))
                    .disabled(newChapterCount == 0)
                    .accessibilityHint("Clears the new marks. Chapters stay unread.")
                    .accessibilityIdentifier("updatesMarkAllSeenButton")
            }
            .layoutPriority(1)
        }
        .padding(.horizontal, Gutter.page)
    }

    private var countText: String {
        newChapterCount == 1 ? "1 new chapter" : "\(newChapterCount) new chapters"
    }

    private var statusText: String {
        if isRefreshing { return "Checking saved titles…" }
        guard let lastChecked else { return "Not checked yet" }
        return "Last checked \(lastChecked.formatted(.relative(presentation: .named)))"
    }
}

// MARK: - Work group

private struct UpdatesWorkGroup: View {
    let group: UpdatesTimeline.WorkGroup
    let resolution: UpdatesChapterResolution?
    let isExpanded: Bool
    let toggle: () -> Void
    let request: () -> Void
    let retry: () -> Void
    let markSeen: () -> Void
    let openSettings: () -> Void
    /// The Work a tapped notification named. Shown by an outline *and* a label, never by
    /// colour alone (spec, Accessibility).
    let isFocused: Bool
    let origin: WorkNavigator.Origin
    var voiceOverFocus: AccessibilityFocusState<WorkID?>.Binding

    @EnvironmentObject private var downloads: DownloadCenter
    @EnvironmentObject private var registry: SourceRegistry
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var updates: UpdateStateStore
    @Environment(\.imageCache) private var imageCache
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var summary: WorkUpdateSummary { group.summary }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if isExpanded {
                chapters
                    // Lazy: a group's chapters are fetched the first time it is both expanded
                    // and on screen — never for a collapsed group or one scrolled past.
                    .onAppear(perform: request)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Ink.surface))
        .overlay(RoundedRectangle(cornerRadius: 12)
            .strokeBorder(isFocused ? Ink.seal : Ink.hairline, lineWidth: isFocused ? 2 : 1))
    }

    private var focusLabel: String { origin == .widget ? "From your widget" : Self.focusedText }

    static let focusedText = "From your notification"

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            NavigationLink {
                MangaDetailView(manga: summary.displayManga, registry: registry)
            } label: {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: Gutter.rail))
                layout {
                    WorkCoverImage(manga: summary.displayManga) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            CoverPlaceholder()
                        }
                    }
                    .frame(width: 44, height: 62)
                    .clipShape(.rect(cornerRadius: Gutter.cardRadius))
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        if isFocused {
                            Text(focusLabel)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Ink.seal)
                        }
                        Text(summary.displayManga.title)
                            .font(.inkDisplay(17))
                            .foregroundStyle(Ink.primary)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                        InkStamp(text: newText, tinted: true)
                        if summary.isMuted {
                            Text("Muted")
                                .font(.caption)
                                .foregroundStyle(Ink.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(summary.accessibilityLabel)
                .accessibilityValue(isFocused ? focusLabel : "")
                .accessibilityHint("Opens the title's chapter list")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("updatesWorkHeader")
            .accessibilityFocused(voiceOverFocus, equals: group.id)
            .accessibilityAction(named: "Mark seen", markSeen)
            // The header is one element, so the menu's items are also offered as named actions,
            // as `WorkUpdateRow` does.
            .accessibilityAction(named: muteTitle, toggleMute)

            VStack(spacing: 0) {
                Menu {
                    Button("Mark seen", systemImage: "checkmark.circle", action: markSeen)
                        .accessibilityIdentifier("updatesWorkMarkSeen")
                    // Notification-actions Amendment 1 item 4: the same control as `WorkUpdateRow`'s.
                    Button(action: toggleMute) {
                        Label(muteTitle, systemImage: summary.isMuted ? "bell" : "bell.slash")
                    }
                    .accessibilityIdentifier("workMuteToggle")
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                        .foregroundStyle(Ink.secondary)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("Actions for \(summary.displayManga.title)")
                .accessibilityIdentifier("updatesWorkMenu")

                Button(action: toggle) {
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .foregroundStyle(Ink.tertiary)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel(isExpanded ? "Hide new chapters" : "Show new chapters")
                .accessibilityValue(summary.displayManga.title)
                .accessibilityIdentifier("updatesWorkExpand")
            }
        }
    }

    private var muteTitle: String {
        summary.isMuted ? "Unmute notifications" : "Mute notifications"
    }

    private func toggleMute() {
        updates.setMuted(!summary.isMuted, workId: summary.id)
    }

    private var newText: String {
        group.ordinals.count == 1 ? "1 new chapter" : "\(group.ordinals.count) new chapters"
    }

    // MARK: Chapters

    @ViewBuilder
    private var chapters: some View {
        VStack(alignment: .leading, spacing: 4) {
            switch resolution {
            case .sourceUnavailable?:
                sourceUnavailable
                ForEach(group.ordinals, id: \.self) { ordinal in
                    ordinalRow(ordinal, detail: nil)
                }
            case .failed(_, let message)?:
                VStack(alignment: .leading, spacing: 6) {
                    InkNotice("Couldn't load chapters. \(message)")
                    HStack(spacing: 16) {
                        Button(action: retry) {
                            Text("Try Again")
                                .frame(minHeight: 44)
                                .contentShape(.rect)
                        }
                        .accessibilityIdentifier("updatesChaptersRetry")
                        chapterListLink
                    }
                    .font(.subheadline.bold())
                    .foregroundStyle(Ink.seal)
                    .frame(minHeight: 44)
                }
                ForEach(group.ordinals, id: \.self) { ordinal in
                    ordinalRow(ordinal, detail: nil)
                }
            case .loaded(let manga, let chapters)?:
                let rows = UpdatesChapterRow.rows(ordinals: group.ordinals, chapters: chapters)
                ForEach(rows) { row in
                    switch row {
                    case .chapter(_, let chapter):
                        readerLink(chapter, manga: manga, chapters: chapters)
                    case .unmatched(let ordinal), .pending(let ordinal):
                        ordinalRow(ordinal, detail: "Not in the current chapter list")
                    }
                }
                if rows.contains(where: { if case .unmatched = $0 { true } else { false } }) {
                    chapterListLink
                        .font(.subheadline.bold())
                        .foregroundStyle(Ink.seal)
                        .frame(minHeight: 44)
                }
            case .loading?, nil:
                // The single loading element covers the visible placeholders too. Hiding
                // those rows left their text outside any accessible frame while fetching.
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(group.ordinals, id: \.self) { ordinal in
                        ordinalRow(ordinal, detail: nil)
                    }
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Loading chapters")
                            .font(.footnote)
                            .foregroundStyle(Ink.secondary)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Loading \(newText) for \(summary.displayManga.title)")
                .accessibilityIdentifier("updatesChaptersLoading")
            }
        }
    }

    private var sourceUnavailable: some View {
        VStack(alignment: .leading, spacing: 6) {
            InkNotice("Source unavailable. Add its repository in Settings to read these chapters.")
            Button("Open Settings", action: openSettings)
                .font(.subheadline.bold())
                .foregroundStyle(Ink.seal)
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier("updatesSourceUnavailable")
    }

    private var chapterListLink: some View {
        NavigationLink {
            MangaDetailView(manga: summary.displayManga, registry: registry)
        } label: {
            Text("View chapter list")
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .accessibilityIdentifier("updatesViewChapterList")
    }

    private func readerLink(_ chapter: Chapter, manga: Manga, chapters: [Chapter]) -> some View {
        NavigationLink {
            if let source = downloads.readerSource(for: manga, exactSource: true) {
                ReaderView(manga: manga, chapter: chapter,
                           source: source,
                           imageCache: imageCache,
                           initialPosition: history.entry(for: chapter, in: manga)?.position,
                           chapters: chapters)
            } else {
                UnavailableSourceView()
            }
        } label: {
            HStack(spacing: 8) {
                ChapterRow(chapter: chapter, manga: manga)
                InkStamp(text: "New", tinted: true)
            }
            .contentShape(.rect)
            // "New" is spoken, not only stamped.
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("updatesChapterLink")
    }

    /// A discovered chapter with no fetched chapter behind it (yet, or at all).
    private func ordinalRow(_ ordinal: ChapterOrdinal, detail: String?) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Chapter \(ordinal.value.description)")
                    .font(.body)
                    .foregroundStyle(Ink.secondary)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Ink.tertiary)
                }
            }
            Spacer(minLength: 0)
            InkStamp(text: "New", tinted: true)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("updatesChapterUnresolved")
    }
}
