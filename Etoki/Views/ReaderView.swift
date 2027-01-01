//
//  ReaderView.swift
//  Etoki
//
//  Chapter reader with three reading modes:
//    • Left → Right  — paged, western order (swipe left to advance).
//    • Right → Left  — paged, manga order (swipe right to advance).
//    • Webtoon       — continuous vertical scroll (manhwa / long-strip).
//
//  Paged pages zoom through the UIScrollView-backed `ZoomableContainer` (native pinch /
//  pan physics, double-tap zooms into the tapped point). The reading mode is per Work,
//  via ReadingModeStore (ADR-0026), so it carries across chapters of that title.
//
//  Everything the reader *fetches* lives in `ReaderViewModel`; this view owns only UI
//  state — the chrome toggle, the pager index, the reading mode, and progress recording.
//  It renders `vm.presentation` rather than branching on loading/error itself, because the
//  bug that split those apart was two branches disagreeing about whether the user could
//  leave. See ADR-0012, and ADR-0013 for the wiring decisions below.
//

import SwiftUI

// MARK: - Strip measurement

/// The vertical reader's measurement cache: every realized strip's frame, the viewport,
/// and the position they imply.
///
/// **Deliberately not `ObservableObject`, and deliberately a reference** (ADR-0014
/// decision 8's amendment). Nothing on screen renders the live position — `pageIndicator`
/// is paged-only — so publishing it would re-evaluate the reader's body on every scroll
/// frame, with N anchor views per realized strip, to render nothing new. `@State` holds
/// the box and never reassigns it, so the reader never invalidates; the throttle and the
/// settle loop read it directly and always see the newest measurement.
///
/// If anything ever *does* need to render from this, that decision has to be reopened
/// rather than worked around.
final class StripMetrics {
    /// Realized strips only, in the reader's named coordinate space. **Replaced whole on
    /// every measurement, never merged**: frames are viewport-relative, so a frame from a
    /// derealized row is only valid at the scroll offset it was taken at, and a stale one
    /// can test as containing the viewport top (ADR-0014 decision 8, second amendment).
    var frames: [Int: StripFrame] = [:]
    var viewport: CGRect = .zero

    /// Last known good. A `nil` capture — nothing measured, overscroll, an undecoded strip,
    /// or the empty preference emitted when the vertical reader tears down — never clears
    /// it, because the mode switch and the exit record read it at exactly that moment.
    /// Only a chapter change clears it.
    var live: ReadingPosition?

    /// The load the mounted vertical reader has been positioned for, `nil` while none is mounted.
    /// Until it names the current load, a measurement shows where the scroll view *happens* to be
    /// — the top, on a fresh mount — and not where the reader is. Capturing it would overwrite
    /// the target restore is about to read. Undecoded images hid this; a PDF strip is decoded
    /// from its first layout (ADR-0014 decision 10, second 2026-11-25 amendment).
    var positionedRequest: Int?

    /// Where the reader was before the strips changed width, while that is being put back. The
    /// scroll view keeps its offset in points, so until then a measurement names another place.
    var resizeTarget: ReadingPosition?
    private var stripWidth: CGFloat = 0

    /// Width over height of every page drawn in this chapter. Turning the device makes the rows
    /// again, and one that held its old shape leaves the pages below it where they were.
    private(set) var pageAspects: [Int: CGFloat] = [:]

    /// Takes a new snapshot. Returns whether the strips changed width under a reader who was
    /// already somewhere: turning the device, or opening or closing one that folds.
    func replaceFrames(_ new: [Int: StripFrame]) -> Bool {
        frames = new
        for (page, strip) in new where strip.isDecoded && strip.rect.height > 0 {
            pageAspects[page] = strip.rect.width / strip.rect.height
        }
        guard let width = new.values.first?.rect.width, width > 0 else { return false }
        defer { stripWidth = width }
        guard stripWidth > 0, abs(width - stripWidth) > 0.5, positionedRequest != nil,
              let place = resizeTarget ?? live else { return false }
        resizeTarget = place
        return true
    }

    /// Measures the live position, if the reader has been positioned for `completedRequest`.
    /// Returns whether the measurement counts.
    func capture(completedRequest: Int) -> Bool {
        guard positionedRequest == completedRequest, resizeTarget == nil else { return false }
        if let position = stripPosition(frames: frames, viewport: viewport) { live = position }
        return true
    }

    /// Raised by the settle loop for its duration. Gates the *record* path, not the
    /// measurement: the loop renders overshoots it then rejects, and overshoot is the only
    /// transient `record`'s max preserves. Set from commit 3.
    var isRestoring = false

    var lastFired: Date?
    var trailingArmed = false

    /// Pages turned in a paged mode count: the vertical reader's old place is only kept while it is
    /// still on the same page.
    func turned(to page: Int) {
        if live != nil, live?.page != page { live = ReadingPosition(page: page) }
    }

    func resetForNewChapter() {
        frames = [:]
        pageAspects = [:]
        live = nil
        resizeTarget = nil
        lastFired = nil
        trailingArmed = false
    }
}

/// Per-row frames. `reduce` merges *siblings within one layout pass*; each pass starts from
/// `defaultValue`, which is what makes the value a snapshot of the currently realized rows
/// rather than an accumulation across passes.
private struct StripFramesKey: PreferenceKey {
    static let defaultValue: [Int: StripFrame] = [:]
    static func reduce(value: inout [Int: StripFrame], nextValue: () -> [Int: StripFrame]) {
        value.merge(nextValue()) { _, newer in newer }
    }
}

/// The top of the row that asks for the next chapter, `nil` while the lazy stack has not made it.
private struct StripEndKey: PreferenceKey {
    static let defaultValue: CGFloat? = nil
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) { value = nextValue() ?? value }
}

/// The reader's scroll coordinate space. Frames measured in it are **viewport-relative** —
/// a strip's `minY` goes negative as it scrolls above the top edge — which is the whole
/// reason `frames` cannot be merged across passes.
private let readerScrollSpace = "webtoonReaderScroll"

// MARK: - Reader

struct ReaderView: View {
    let manga: Manga

    @StateObject private var vm: ReaderViewModel
    @State private var pdfSession = PDFDocumentSession()

    /// - Parameter source: where pages come from. Passed in rather than resolved here,
    ///   because this `init` builds a `@StateObject` and so runs before the environment
    ///   exists — the only registry it could reach itself is the singleton, which is not
    ///   always the graph's. Every caller reads `SourceRegistry` from the environment.
    /// - Parameter imageCache: the graph-owned cache used by the reader's page loads and
    ///   prefetches. Passed in because this initializer runs before the environment exists.
    init(manga: Manga, chapter: Chapter, source: MangaSource,
         imageCache: ImageCache,
         initialPosition: ReadingPosition? = nil,
         chapters: [Chapter] = []) {
        self.manga = manga
        _vm = StateObject(wrappedValue: ReaderViewModel(manga: manga, chapter: chapter,
                                                       chapters: chapters,
                                                       initialPosition: initialPosition
                                                           ?? ReadingPosition(page: 0),
                                                       source: source,
                                                       imageCache: imageCache))
        _progressChapterID = State(initialValue: chapter.id)
    }

    @EnvironmentObject private var readingModes: ReadingModeStore
    @EnvironmentObject private var works: WorkStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var analytics: AnalyticsRecorder
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @AppStorage(ReaderSettingsKey.keepScreenOn) private var keepScreenOn = true
    @AppStorage(ReaderSettingsKey.tapSidesToTurn) private var tapSidesToTurn = false
    @AppStorage(ReaderSettingsKey.background) private var background = ReaderBackground.paper
    @AppStorage(ReaderSettingsKey.dimPages) private var dimPages = false
    @AppStorage(ReaderSettingsKey.twoPages) private var twoPages: Bool?
    @AppStorage(ReaderSettingsKey.firstPageAlone) private var firstPageAlone = true
    @AppStorage(FoldLayout.deviceFoldsKey) private var deviceFolds = false
    @State private var isLandscape = false
    /// On the inner screen of a device that folds, flat or bent.
    @State private var hasFold = false
    @AppStorage(ReaderSettingsKey.coverWhenClosed) private var coverWhenClosed = false
    /// The page a phone was closed on, while its cover stands in for the chapter.
    @State private var closedOnPage: Int?
    /// The phone has been open since this chapter's reader appeared, or since it was last closed.
    @State private var wasOpen = false
    /// Counts the times the vertical strips changed width, so the reader's place is put back each time.
    @State private var stripResizes = 0
    /// Pages found to be wider than tall once drawn, by chapter: a late report for the chapter just
    /// left must not split a pair in this one.
    @State private var widePages: [String: Set<Int>] = [:]
    @AppStorage(ReaderSettingsKey.rotation) private var rotation = ReaderRotation.automatic

    /// The page under the reader's finger while they drag the slider. The pager moves only when
    /// they let go, so a drag does not load, or record, every page it passes.
    @State private var scrubbedPage: Int?
    @State private var showsChapterList = false
    @State private var showsPageSettings = false

    /// The open title's Work. Opening a chapter mints it, so `nil` is not expected; when it
    /// happens the menu edits the default instead (ADR-0026).
    private var workID: WorkID? {
        works.workId(for: listingKey)
    }

    private var listingKey: ListingKey { ListingKey(sourceId: manga.sourceId, mangaId: manga.id) }

    /// The mode in force: the Work's own, else a Source's staged hint for a title not yet
    /// minted, else the default. Every existing read of `mode` (layout,
    /// `.onChange(of: mode)`, page order) keeps working against it.
    private var mode: ReadingMode {
        privateMode ?? readingModes.effectiveMode(for: workID, listing: listingKey)
    }

    /// The mode picked during private reading for a title the app does not know. Nothing about the
    /// title is saved then, and changing the default instead would change every other title.
    @State private var privateMode: ReadingMode?

    /// The menu's selection: `nil` is "Default".
    private var modeSelection: Binding<ReadingMode?> {
        Binding(
            get: {
                // Not one chain of `??`: `mode(for:)` is optional too, and Swift then settles on a
                // reading of the chain that always answers `nil`.
                if let privateMode { return privateMode }
                guard let workID else { return readingModes.defaultMode }
                return readingModes.mode(for: workID)
            },
            set: { newValue in
                if workID == nil, history.isPrivate {
                    privateMode = newValue
                } else if let id = workID {
                    if let newValue {
                        readingModes.set(newValue, for: id)
                    } else { readingModes.clear(for: id) }
                } else if let newValue {
                    readingModes.defaultMode = newValue
                }
            }
        )
    }

    private var modeAccessibilityValue: String {
        let own = privateMode != nil || workID.flatMap { readingModes.mode(for: $0) } != nil
        return "\(mode.label), \(own ? "this title" : "default")"
    }

    @State private var currentPage = 0
    @State private var showChrome = true

    /// Held by `ReaderView` rather than by `verticalReader`, so the live position survives a
    /// reading-mode switch — which is what lets each mode resume from the other's notion of
    /// where the reader is (ADR-0014 decision 8's correction).
    @State private var metrics = StripMetrics()

    /// How often the vertical reader is allowed to hand a position to the store while
    /// scrolling. Leading edge plus one trailing fire per window (ADR-0014 decision 5).
    private let recordWindow: TimeInterval = 1

    /// Settle-loop timings. The budget and the stopping rule live in `settleStep`; these are
    /// only how long the view is willing to wait for the layout to answer.
    private let settleRealizeTimeout: TimeInterval = 1.5
    private let settleRemeasureWait: TimeInterval = 0.05
    private let settlePollInterval = 8

    /// A key press the vertical reader has not answered yet.
    @State private var keyScroll: KeyScroll?
    private struct KeyScroll: Equatable {
        let id = UUID()
        let forward: Bool
    }

    /// The chapter the progress counters above belong to. The view model commits a chapter
    /// change only on success, so a mismatch here is a reliable "we really moved".
    @State private var progressChapterID: String

    /// The load `didCompleteLoad` has already processed.
    ///
    /// Restore and `didCompleteLoad` are driven by the *same* marker, so this is the only
    /// honest way for restore to know whether the state it reads — `currentPage`, `metrics` —
    /// belongs to this load yet. `progressChapterID` cannot answer it: `init` seeds it with
    /// the chapter id, so on a first open it matches before anything has run.
    @State private var loadedRequest: Int?
    @State private var hasShownPages = false

    /// The chapter the *scroll view* has been positioned for. A `ScrollView` keeps its
    /// content offset when the pages under it are replaced, so this is what distinguishes
    /// "already at the top of this chapter" from "still at the bottom of the last one".
    @State private var scrolledChapterID: String?

    /// The chapter whose next-chapter load has been requested and has not finished, so that
    /// scrolling at the bottom of the strip asks only once.
    @State private var advanceRequestedFor: String?

    /// Which failure the user has already seen. Compared against the view model's completion
    /// marker rather than the message text, so an identical error twice in a row still shows
    /// twice. Dismissal is UI state; the model is never mutated to hide a banner (ADR-0013).
    @State private var acknowledgedRequest: Int?

    /// `showChrome` is the user's own toggle; a screen with nothing to read forces the bar
    /// visible regardless, because the only dismiss control lives in it. Derived, never
    /// assigned — see ADR-0012.
    private var chromeVisible: Bool { showChrome || vm.presentation.chromeForced }

    private var visibleBanner: String? {
        guard acknowledgedRequest != vm.lastCompletedRequest else { return nil }
        return vm.presentation.banner
    }

    var body: some View {
        ZStack {
            pageBackground.ignoresSafeArea()

            switch vm.presentation.body {
            case .error(let message, let canRetry):
                errorState(message, canRetry: canRetry)
            case .loading:
                loadingState
            case .content:
                content
                if dimPages {
                    Color.black.opacity(ReaderControls.dimOpacity)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
        .overlay(alignment: .top) {
            VStack(spacing: 10) {
                if chromeVisible {
                    topBar.transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
                if let message = visibleBanner {
                    banner(message).transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
            }
        }
        .overlay(alignment: .bottom) {
            if chromeVisible && !vm.pages.isEmpty {
                bottomBar.transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onGeometryChange(for: Bool.self) { $0.size.width > $0.size.height } action: { isLandscape = $0 }
        .background {
            // Measured over the whole screen: the camera sits outside the safe area.
            Color.clear
                .onGeometryChange(for: FoldPosture?.self) {
                    FoldLayout.posture(in: $0.size, regions: $0.displayRegions)
                } action: { foldChanged(to: $0) }
                .ignoresSafeArea()
        }
        .modifier(HiddenBehindClosedBook(isHidden: closedOnPage != nil))
        .overlay {
            if let page = closedOnPage {
                ClosedBookView(manga: manga, place: "Chapter \(vm.currentChapter.number), page \(page + 1) of \(vm.pages.count)") {
                    closedOnPage = nil
                }
            }
        }
        // A chosen background brings its own light or dark ink for everything drawn on it.
        .environment(\.colorScheme, readerScheme)
        // The status bar follows the app, so over the opposite background it could not be read.
        .statusBarHidden(!chromeVisible || closedOnPage != nil || readerScheme != systemScheme)
        .background(ReaderKeyCommands(onPress: pressed))
        .sheet(isPresented: $showsChapterList) {
            ReaderChapterList(chapters: vm.chapters, currentID: vm.currentChapter.id) { chapter in
                showsChapterList = false
                open(chapter)
            }
        }
        // A closed book is not being read, so the phone may sleep.
        .keepsScreenOn(keepScreenOn && closedOnPage == nil)
        .onAppear { ReaderRotationLock.hold(rotation) }
        .onChange(of: rotation) { _, new in ReaderRotationLock.hold(new) }
        .onDisappear { ReaderRotationLock.hold(.automatic) }
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .background(TabSidebarHider())
        .task {
            recordChapterOpen()
            readingModes.commitStagedHint(for: listingKey)
            await vm.begin()
        }
        // The first page turn mints the Work (`HistoryStore.record`); a Source's staged
        // hint becomes the Work's own mode then, so it survives the reader closing.
        .onChange(of: workID) { _, _ in readingModes.commitStagedHint(for: listingKey) }
        .onChange(of: vm.lastCompletedRequest) { _, _ in didCompleteLoad() }
        // Entering a paged mode adopts the vertical reader's live position. `currentPage` is
        // otherwise assigned only in `didCompleteLoad`, so webtoon strip 5 → paged used to
        // land on the page the chapter was opened at (ADR-0014 decision 8's correction).
        .onChange(of: mode) { _, newMode in
            if newMode.isPaged, let live = metrics.live { currentPage = live.page }
        }
    }

    /// Everything the view does after a load finishes, in one place and one order.
    ///
    /// The order is the point (ADR-0013): three separate `onChange` observers would leave
    /// `advanceProgress` racing the counter reset, and if it lost, page 0 of a new chapter
    /// would go unrecorded until the reader swiped. SwiftUI's observer ordering is not a
    /// documented guarantee, so this does not depend on it.
    private func didCompleteLoad() {
        loadedRequest = vm.lastCompletedRequest
        // Whatever was asked for is over. A failed advance can be asked for again by scrolling,
        // and a chapter the strip already ran past may run on again after going back to it.
        advanceRequestedFor = nil
        let stayedOnChapter = vm.currentChapter.id == progressChapterID
        if !stayedOnChapter {
            progressChapterID = vm.currentChapter.id
            // Strip indices overlap between chapters, so the old chapter's strip 3 would
            // otherwise answer for the new one's until the next layout pass replaced it.
            metrics.resetForNewChapter()
        }
        recordChapterOpen()
        // The reader may have read on while another chapter failed to load. A page that exists is
        // where they are; only a card they were waiting on has to be left.
        if stayedOnChapter, hasShownPages, vm.pages.indices.contains(currentPage) { return }
        hasShownPages = !vm.pages.isEmpty
        currentPage = vm.pagerTarget.page
        // The open-time record is what puts a chapter into History at all (`isRead` is "has
        // an entry") and what mints the Work. It has to stay: in the vertical reader,
        // opening a chapter and leaving before any measurement lands records nothing.
        recordProgress(vm.pagerTarget)
        // A chapter opened on a pair shows both pages without the pager ever moving.
        if showsPairs { recordShownPages(at: vm.pagerTarget.page) }
    }

    private func recordChapterOpen() {
        if vm.claimChapterOpen(), !history.isPrivate { analytics.readerOpened(mode) }
    }

    private func errorState(_ message: String, canRetry: Bool) -> some View {
        VStack(spacing: 16) {
            InkNotice(message)

            // Retry appears only when retrying could work. The way *out* is the ✕ in the top
            // bar, which `chromeForced` guarantees is on screen whenever this state renders.
            if canRetry {
                Button {
                    Task { await vm.retry() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.clockwise")
                        Text("Retry")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Ink.seal)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Ink.sealSoft))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Ink.seal, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(Gutter.page)
    }

    /// Auto-dismisses as well as being tappable: requiring a tap to clear an error the user
    /// did not cause is poor manners, and swiping into the dead chapter again brings it back.
    private func banner(_ message: String) -> some View {
        ReaderBanner(message) { acknowledgeBanner() }
            .task(id: vm.lastCompletedRequest) {
                try? await Task.sleep(for: .seconds(5))
                acknowledgeBanner()
            }
    }

    private func acknowledgeBanner() {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
            acknowledgedRequest = vm.lastCompletedRequest
        }
    }

    private var pageBackground: Color {
        switch background {
        case .paper: return Ink.background
        case .black: return .black
        case .white: return .white
        }
    }

    private var readerScheme: ColorScheme {
        switch background {
        case .paper: return systemScheme
        case .black: return .dark
        case .white: return .light
        }
    }

    /// A tap on a page: the sides turn it when the reader asked for that, anywhere else shows or
    /// hides the controls.
    private func tapped(at fraction: CGFloat?) {
        if let page = ReaderControls.turn(fraction: fraction.map(Double.init), mode: mode, enabled: tapSidesToTurn,
                                          current: currentPage, stops: pagerStops) {
            turn(to: page)
        } else {
            toggleChrome()
        }
    }

    private func turn(to page: Int) {
        withAnimation(reduceMotion ? nil : .default) { currentPage = page }
    }

    private func open(_ chapter: Chapter) {
        let position = mode.isPaged
            ? ReadingPosition(page: ReaderControls.sliderPage(current: currentPage, pageCount: vm.pages.count))
            : metrics.live ?? vm.pagerTarget
        Task { await vm.open(chapter, leaving: position) }
    }

    /// Only closing an open phone shows the cover: a chapter opened on the outer screen is being
    /// read there.
    private func foldChanged(to posture: FoldPosture?) {
        switch posture {
        case .open:
            hasFold = true
            wasOpen = true
            if !deviceFolds { deviceFolds = true }
            closedOnPage = nil
        case .closed:
            if wasOpen, coverWhenClosed, !vm.pages.isEmpty {
                showsChapterList = false
                showsPageSettings = false
                let strip = metrics.resizeTarget ?? metrics.live
                closedOnPage = ReaderControls.sliderPage(current: mode.isPaged ? currentPage : strip?.page ?? currentPage,
                                                         pageCount: vm.pages.count)
            }
            hasFold = false
            wasOpen = false
        case nil:
            // iOS passes through this on the way to either screen, so it says nothing of `wasOpen`.
            hasFold = false
        }
    }

    private func pressed(_ key: ReaderKeyCommands.Key) {
        guard closedOnPage == nil else {
            closedOnPage = nil
            return
        }
        // A panel over the page: only Escape is for the reader, and it closes the panel.
        guard !showsPageSettings, !showsChapterList else {
            if key == .escape { (showsPageSettings, showsChapterList) = (false, false) }
            return
        }
        switch key {
        case .left: step(forward: mode == .rightToLeft)
        case .right: step(forward: mode != .rightToLeft)
        case .up, .down:
            guard !mode.isPaged else { return }
            step(forward: key == .down)
        case .space: step(forward: true)
        case .escape: dismiss()
        }
    }

    private func step(forward: Bool) {
        guard !vm.pages.isEmpty else { return }
        guard mode.isPaged else {
            keyScroll = KeyScroll(forward: forward)
            return
        }
        if let page = ReaderControls.step(forward: forward, current: currentPage, stops: pagerStops) { turn(to: page) }
    }

    private func scrollStrip(_ press: KeyScroll?, using proxy: ScrollViewProxy) {
        guard let press, !metrics.isRestoring, metrics.resizeTarget == nil,
              let jump = stripJump(forward: press.forward, frames: metrics.frames, viewport: metrics.viewport,
                                   pageCount: vm.pages.count) else { return }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) {
            switch jump {
            case .slice(let anchor): proxy.scrollTo(anchor, anchor: .top)
            case .pageTop(let page): proxy.scrollTo(page, anchor: .top)
            case .pageBottom(let page): proxy.scrollTo(page, anchor: .bottom)
            case .end: proxy.scrollTo(StripJump.end, anchor: .bottom)
            }
        }
    }

    private func toggleChrome() {
        // The panel leaves the page free to tap, and hangs from a button this would hide.
        if showsPageSettings {
            showsPageSettings = false
            return
        }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) { showChrome.toggle() }
    }

    /// The one door to the store. Monotonicity is the store's job now (ADR-0014 decision 3),
    /// so there is no view-side latch left — only the two things the *view* knows: that the
    /// position belongs to the chapter this view believes it is showing, and that it names a
    /// page that exists.
    private func recordProgress(_ position: ReadingPosition) {
        guard progressChapterID == vm.currentChapter.id else { return }
        guard !vm.pages.isEmpty, position.page >= 0, position.page < vm.pages.count else { return }
        history.record(manga: manga, chapter: vm.currentChapter,
                       position: position, pageCount: vm.pages.count)
    }

    // MARK: Live position (vertical mode)

    /// Called on every measurement the vertical reader reports.
    ///
    /// Two jobs, in order: keep `metrics.live` current — sticky, so a `nil` capture leaves
    /// the last known position alone — and decide whether this measurement is allowed to
    /// reach the store.
    private func measurementChanged() {
        guard metrics.capture(completedRequest: vm.lastCompletedRequest) else { return }
        guard !metrics.isRestoring else { return }

        let now = Date()
        switch recordAction(now: now, lastFired: metrics.lastFired,
                            window: recordWindow, trailingArmed: metrics.trailingArmed) {
        case .recordNow:
            metrics.lastFired = now
            recordLivePosition()
        case .scheduleTrailing(let deadline):
            metrics.trailingArmed = true
            Task { @MainActor in
                let wait = deadline.timeIntervalSinceNow
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                metrics.trailingArmed = false
                guard !metrics.isRestoring else { return }
                metrics.lastFired = Date()
                recordLivePosition()
            }
        case .ignore:
            break
        }
    }

    /// Loads the next chapter once the row below its card is on screen.
    ///
    /// The new chapter replaces the pages under a scroll view that keeps its offset, so its own
    /// last row can be on screen before the strip is back at the top. Only a measurement taken
    /// after the strip was placed for the current load counts; without that the reader skips
    /// several chapters in a row.
    private func runOnIfAtEnd(rowTop: CGFloat?) {
        guard let rowTop, rowTop < metrics.viewport.maxY,
              metrics.positionedRequest == vm.lastCompletedRequest,
              advanceRequestedFor != vm.currentChapter.id else { return }
        advanceRequestedFor = vm.currentChapter.id
        Task {
            // A narrower strip is shorter, so a resize can bring this row on screen by itself. The
            // same layout pass says so, but not necessarily before this.
            guard metrics.resizeTarget == nil else {
                advanceRequestedFor = nil
                return
            }
            await vm.loadNext()
        }
    }

    /// The trailing fire deliberately outlives the view — `metrics` is a reference and
    /// `progressChapterID` reads through `@State` storage, so a tick that lands after a
    /// chapter advance is dropped by `recordProgress`'s guard rather than written against
    /// the wrong chapter (ADR-0014 decision 6).
    private func recordLivePosition() {
        guard let live = metrics.live else { return }
        recordProgress(live)
    }

    // MARK: Restore (vertical mode)

    /// Where the vertical reader should land after a load.
    ///
    /// The live position wins, so a mid-chapter mode switch resumes where the reader *is*
    /// rather than where the chapter was entered. `currentPage` is the paged modes' live
    /// truth — but it is assigned in `didCompleteLoad`, which is driven by the same marker
    /// as the task that calls this, so on a chapter advance it may not have run yet. Until
    /// it has, `pagerTarget` is the only value that belongs to the new chapter.
    private var restoreTarget: ReadingPosition {
        guard loadedRequest == vm.lastCompletedRequest else { return vm.pagerTarget }
        return resumeTarget(live: metrics.live, currentPage: currentPage, landing: vm.pagerTarget)
    }

    /// Scroll to the saved position, then keep correcting until the measurement agrees.
    ///
    /// One scroll is not enough: every strip is a 460pt placeholder until its image decodes,
    /// so an aim taken at that moment is against a layout that grows underneath it — and
    /// every strip *above* the target grows too. The loop re-reads the real frames after
    /// each attempt (ADR-0014 decisions 9 and 10).
    private func restorePosition(using proxy: ScrollViewProxy) async {
        let isNewChapter = scrolledChapterID != vm.currentChapter.id
        switch restorePlan(target: restoreTarget, isNewChapter: isNewChapter) {
        case .none:
            return
        case .top:
            // Arriving in a new chapter is a scroll, not a no-op: the scroll view is still
            // holding the offset from the chapter the reader just left.
            scrolledChapterID = vm.currentChapter.id
            proxy.scrollTo(0, anchor: .top)
            return
        case .settle(let position):
            scrolledChapterID = vm.currentChapter.id
            await settle(at: position, using: proxy)
        }
    }

    private func settle(at target: ReadingPosition, using proxy: ScrollViewProxy) async {
        // Silences the recorder for the duration: the loop renders overshoots it then
        // rejects, and overshoot is the only transient the store's max would preserve.
        metrics.isRestoring = true
        defer { metrics.isRestoring = false }

        let realizeBy = Date().addingTimeInterval(settleRealizeTimeout)
        guard await realize(target.page, by: realizeBy, using: proxy) else { return }

        var aim: StripAnchor?
        var restingTop: CGFloat?
        var attempt = 0
        var isSettled = false
        while attempt < settleAttemptBudget, !Task.isCancelled {
            let strip = measuredStrip(target.page)
            let step = settleStep(target: target, strip: strip, viewport: metrics.viewport,
                                  currentAim: aim, attempt: attempt, restingTop: restingTop)
            // Looked at twice: the rows above can still be changing height.
            if step == .stop, isSettled { return }
            isSettled = step == .stop
            switch step {
            case .stop:
                break
            case .realize(let page):
                aim = nil
                restingTop = nil
                proxy.scrollTo(page, anchor: .top)
                // A lost scroll is waited out in time, not attempts: while the reader is still
                // being presented, ten attempts are gone in half a second.
                if Date() >= realizeBy { attempt += 1 }
            case .repeatScroll(let anchor):
                proxy.scrollTo(anchor, anchor: .top)
                if Date() >= realizeBy { attempt += 1 }
            case .scroll(let anchor):
                if aim == nil { restingTop = strip?.rect.minY }
                aim = anchor
                proxy.scrollTo(anchor, anchor: .top)
                attempt += 1
            }
            await waitForRemeasure(of: target.page)
        }
    }

    /// Step zero of settling: wait for the target row to exist and be measured. This *replaces*
    /// ADR-0013's fixed 50ms sleep: the wait is now on the thing the scroll needs, not on
    /// a number that happened to work. Returns whether it got there in time.
    private func realize(_ page: Int, by deadline: Date, using proxy: ScrollViewProxy) async -> Bool {
        // The viewport too: a PDF strip has its height at once, before the scroll view can obey a
        // scroll, and the loop cannot tell a lost scroll from a landed one without it.
        while measuredStrip(page) == nil || metrics.viewport.height <= 0 {
            guard !Task.isCancelled, Date() < deadline else { return false }
            proxy.scrollTo(page, anchor: .top)
            try? await Task.sleep(for: .milliseconds(settlePollInterval))
        }
        return true
    }

    /// A strip is only usable once it has a height; a realized-but-unlaid-out row has none.
    private func measuredStrip(_ page: Int) -> StripFrame? {
        guard let strip = metrics.frames[page], strip.rect.height > 0 else { return nil }
        return strip
    }

    /// Give the layout a chance to answer: poll until the target strip's frame changes, or
    /// the wait runs out. Waiting on the measurement rather than on a fixed duration is what
    /// makes the loop as fast as a warm cache allows and as patient as a cold one needs.
    private func waitForRemeasure(of page: Int) async {
        let before = metrics.frames[page]
        let deadline = Date().addingTimeInterval(settleRemeasureWait)
        while metrics.frames[page] == before {
            guard !Task.isCancelled, Date() < deadline else { return }
            try? await Task.sleep(for: .milliseconds(settlePollInterval))
        }
    }

    // MARK: Content per mode

    @ViewBuilder private var content: some View {
        switch mode {
        case .vertical:
            verticalReader
        case .leftToRight, .rightToLeft:
            pagedReader
        }
    }

    private var pagedReader: some View {
        TabView(selection: pagerSelection) {
            ForEach(pageOrder, id: \.self) { index in
                if index == -1, let prev = vm.previousChapter {
                    InterstitialPage(chapter: prev, isNext: false, gap: vm.gap(to: prev), onTap: tapped)
                        .tag(index)
                } else if index >= 0, index < vm.pages.count {
                    let group = spreads.group(of: index)
                    ZoomablePages(pages: group.map { .init(index: $0, page: vm.pages[$0]) }, session: pdfSession,
                                  isRightToLeft: mode == .rightToLeft,
                                  isActive: group.contains(currentPage),
                                  pageCount: vm.pages.count, reportTarget: vm.reportTarget,
                                  pagePolicy: vm.pageImagePolicy,
                                  onWide: { [id = vm.currentChapter.id] in widePages[id, default: []].insert($0) },
                                  onTap: tapped)
                        .ignoresSafeArea()
                        .tag(index)
                } else if index == vm.pages.count, let next = vm.nextChapter {
                    InterstitialPage(chapter: next, isNext: true, gap: vm.gap(to: next), onTap: tapped)
                        .tag(index)
                } else {
                    advanceTriggerPage(at: index)
                        .tag(index)
                }
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .ignoresSafeArea()
        .id("\(mode.rawValue)-\(showsPairs)")
        // Turning the device can bring a page on screen without the pager moving.
        .onChange(of: showsPairs) { _, _ in recordShownPages(at: currentPage) }
        .onChange(of: currentPage) { _, newValue in
            if newValue >= 0, newValue < vm.pages.count {
                // Now, not on the mode switch: the vertical reader looks up its place before that runs.
                metrics.turned(to: newValue)
                recordShownPages(at: newValue)
            } else if newValue == vm.pages.count + 1 {
                Task { await vm.loadNext() }
            } else if newValue == -2 {
                Task { await vm.loadPrevious() }
            }
        }
    }

    /// The page whose only job is to *request* the adjacent chapter, and therefore the right
    /// place to report on it.
    ///
    /// `pageOrder`'s extras are 0 or 2, so this branch is reached by exactly two indices —
    /// `-2` and `pages.count + 1`, the two the pager treats as advance triggers. It used to
    /// render `Color.clear`, which was invisible only because clearing `pages` first tore the
    /// pager down and showed the full-screen spinner instead. Load-then-commit keeps the pager
    /// up, so without this the user swipes onto a blank screen for the whole fetch (ADR-0013).
    @ViewBuilder private func advanceTriggerPage(at index: Int) -> some View {
        if let chapter = index < 0 ? vm.previousChapter : vm.nextChapter {
            InterstitialPage(chapter: chapter, isNext: index > 0, gap: vm.gap(to: chapter),
                             isLoading: vm.isLoading, onTap: tapped)
        } else {
            Color.clear
        }
    }

    /// Every pager index in reading order: the pages, plus the chapter card and the trigger page
    /// on each side that has a neighbour.
    private var pageRange: Range<Int> {
        let prevExtra = vm.previousChapter != nil ? 2 : 0
        let nextExtra = vm.nextChapter != nil ? 2 : 0
        return -prevExtra..<(vm.pages.count + nextExtra)
    }

    /// Side by side unless the reader said otherwise, where the screen itself opens like a book.
    private var showsPairs: Bool { (twoPages ?? hasFold) && isLandscape && mode.isPaged }

    /// What the page settings explain themselves against.
    private var showing: ReaderShowing {
        var isPDF = false
        if case .pdf? = vm.pages.first { isPDF = true }
        return ReaderShowing(mode: mode, isPair: shownPages.count > 1, isPDF: isPDF)
    }

    private var spreads: ReaderSpreads {
        ReaderSpreads(pageCount: vm.pages.count, paired: showsPairs, firstAlone: firstPageAlone,
                      wide: widePages[vm.currentChapter.id] ?? [])
    }

    /// Every index the pager rests on, in reading order: `pageRange` with each pair as its first page.
    private var pagerStops: [Int] {
        Array(pageRange.lowerBound..<0) + spreads.starts + Array(vm.pages.count..<pageRange.upperBound)
    }

    private var pageOrder: [Int] {
        mode == .rightToLeft ? pagerStops.reversed() : pagerStops
    }

    /// `currentPage` stays the reader's own page, so it survives turning the device; the pager only
    /// knows the first page of a pair.
    private var pagerSelection: Binding<Int> {
        Binding(get: { spreads.group(of: currentPage).lowerBound },
                set: { if $0 != spreads.group(of: currentPage).lowerBound { currentPage = $0 } })
    }

    /// Both pages of a pair have been seen, so the second is the position. Recording the first would
    /// leave a chapter that ends on a pair unread for good.
    private func recordShownPages(at page: Int) {
        guard vm.pages.indices.contains(page) else { return }
        recordProgress(ReadingPosition(page: spreads.group(of: page).upperBound - 1))
    }

    private var verticalReader: some View {
        // iOS reports the fold a pass late, so opening one lays the strips out twice. `replaceFrames`
        // keeps the same place through both.
        GeometryReader { geo in
            verticalStrips(width: FoldLayout.stripWidth(in: geo.size, hasFold: geo.displayRegions.hasFold))
        }
        .ignoresSafeArea()
    }

    private func verticalStrips(width: CGFloat?) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    // No `onAppear` progress here any more: a row's `onAppear` fires no later
                    // than its top reaching the viewport *bottom*, so it recorded a strip the
                    // reader had not reached, and the max then made that win over the real
                    // position — resuming a full viewport ahead (ADR-0014 decision 7). In
                    // vertical mode the viewport top is the only position feed.
                    ForEach(Array(vm.pages.enumerated()), id: \.offset) { index, page in
                        Group {
                            switch page {
                            case .image(let url):
                                WebtoonPage(url: url, index: index, pageCount: vm.pages.count, metrics: metrics,
                                            reportTarget: vm.reportTarget, pagePolicy: vm.pageImagePolicy)
                            case .pdf(let documentURL, let pageIndex):
                                WebtoonPDFPage(documentURL: documentURL, pageIndex: pageIndex,
                                               session: pdfSession, index: index, pageCount: vm.pages.count)
                            }
                        }
                        .id(index)
                    }
                    if !vm.pages.isEmpty && !vm.isLoading {
                        if let next = vm.nextChapter {
                            InterstitialPage(chapter: next, isNext: true, gap: vm.gap(to: next))
                                .containerRelativeFrame(.vertical) { height, _ in height * 0.8 }

                            // Measured, not `onAppear`: a lazy stack makes a row before it is
                            // on screen, and a new chapter first lays out at the old one's
                            // offset. See `runOnIfAtEnd`.
                            GeometryReader { row in
                                Color.clear.preference(key: StripEndKey.self,
                                                       value: row.frame(in: .named(readerScrollSpace)).minY)
                            }
                            .frame(height: 50)
                            .id(StripJump.end)
                        } else {
                            endMark.id(StripJump.end)
                        }
                    }
                }
                .frame(maxWidth: width ?? .infinity)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onTapGesture(perform: toggleChrome)
            }
            .ignoresSafeArea()
            .coordinateSpace(.named(readerScrollSpace))
            // The viewport, in the same space the strips report in — so its top is 0 and the
            // pure function stays general enough to test against any rectangle.
            // Not a preference: the one this replaced only ever arrived as its zero default.
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                metrics.viewport = CGRect(origin: .zero, size: size)
                measurementChanged()
            }
            .onPreferenceChange(StripFramesKey.self) { frames in
                if metrics.replaceFrames(frames) { stripResizes += 1 }   // replaced, never merged
                measurementChanged()
            }
            .onPreferenceChange(StripEndKey.self) { top in runOnIfAtEnd(rowTop: top) }
            .onChange(of: keyScroll) { _, press in scrollStrip(press, using: proxy) }
            // Covers "stop scrolling, immediately tap ✕", which the trailing fire alone
            // leaves up to a window short — a `Task`-scheduled trailing tick can outlive the
            // view, but nothing guarantees it lands before the pop. Also fires on a
            // reading-mode switch, which is the other way out of this reader.
            .onDisappear {
                metrics.positionedRequest = nil
                guard !metrics.isRestoring else { return }
                recordLivePosition()
            }
            // Restores position on a *commit* only. A failed advance leaves the reader at the
            // bottom of a chapter that is still fully rendered — a legitimate place to be —
            // so unlike the pager, nothing retreats here.
            //
            // `task(id:)` rather than `onChange(of:)`, because this view is mounted *late*: on
            // the first open the body is `.loading` while pages are empty, so the vertical
            // reader does not exist yet when the load completes and bumps the marker. An
            // observer would never see that change and resume silently did nothing — the whole
            // time, since the observer this replaced had the same flaw. `task(id:)` runs on
            // appearance as well as on change, which is exactly the difference. Chapter
            // advances were unaffected either way: `pages` stays populated across a commit, so
            // the reader stays mounted.
            .task(id: vm.lastCompletedRequest) {
                let request = vm.lastCompletedRequest
                if vm.errorMessage == nil { await restorePosition(using: proxy) }
                // A cancelled task belongs to a load, or a mount, that is already over.
                guard !Task.isCancelled else { return }
                metrics.positionedRequest = request
                // A reader who has not scrolled yet has a place too, which a resize must keep.
                _ = metrics.capture(completedRequest: request)
            }
            .task(id: stripResizes) {
                guard let place = metrics.resizeTarget else { return }
                await settle(at: place, using: proxy)
                // Cancelled by the next width, which puts back the same place.
                guard !Task.isCancelled else { return }
                metrics.resizeTarget = nil
            }
        }
    }

    // MARK: Chrome

    /// Floating top bar shown only while chrome is visible: exit + mode picker.
    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                chromeIcon("xmark", tint: Ink.primary)
            }
            // The reader hides both bars, so this is the only way out; an icon with no
            // label leaves it unreachable to VoiceOver and unaddressable to UI tests.
            .accessibilityLabel("Close reader")
            .accessibilityInputLabels(["Close", "Close reader"])
            .accessibilityIdentifier("readerCloseButton")
            Spacer()

            Button { showsChapterList = true } label: {
                VStack(spacing: 2) {
                    HStack(spacing: 4) {
                        Text("Chapter \(vm.currentChapter.number)")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Ink.primary)
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Ink.secondary)
                    }
                    if let title = vm.currentChapter.title, !title.isEmpty {
                        Text(title)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Ink.secondary)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Capsule().fill(reduceTransparency ? Ink.surface : Ink.surface.opacity(0.92)))
                .overlay(Capsule().strokeBorder(Ink.hairline, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows the chapter list")
            .accessibilityIdentifier("readerChapterListButton")

            Spacer()
            Menu {
                Picker("Reading Mode", selection: modeSelection) {
                    if workID != nil {
                        Label("Default (\(readingModes.defaultMode.label))", systemImage: "circle.dashed")
                            .tag(ReadingMode?.none)
                    }
                    ForEach(ReadingMode.allCases) { m in
                        Label(m.label, systemImage: m.symbol).tag(Optional(m))
                    }
                }
                if ReaderRotation.isOffered {
                    Picker(selection: $rotation) {
                        ForEach(ReaderRotation.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                    } label: {
                        Label("Screen rotation", systemImage: rotation.symbol)
                    }
                    .pickerStyle(.menu)
                }
                Divider()
                if deviceFolds {
                    Toggle(isOn: $coverWhenClosed) { Label("Show the cover when closed", systemImage: "book.closed") }
                        .accessibilityIdentifier("readerCoverWhenClosed")
                }
                Button { showsPageSettings = true } label: { Label("Page settings", systemImage: "slider.horizontal.3") }
            } label: {
                chromeIcon("book.pages", tint: Ink.seal)
            }
            .popover(isPresented: $showsPageSettings) {
                ReaderComfortPanel(showing: showing, isShort: verticalSizeClass == .compact,
                                   isLandscape: isLandscape)
            }
            .accessibilityLabel("Reading options")
            .accessibilityInputLabels(["Reading options", "Reading mode", "Mode"])
            .accessibilityValue(modeAccessibilityValue)
            .accessibilityIdentifier("readerModeMenu")
        }
        .padding(.horizontal, Gutter.page)
        .padding(.top, 8)
        .clearOfWindowControls()
    }

    private func chromeIcon(_ symbol: String, tint: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 44, height: 44)
            .background(Circle().fill(reduceTransparency ? Ink.surface : Ink.surface.opacity(0.92)))
            .overlay(Circle().strokeBorder(Ink.hairline, lineWidth: 1))
            .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
    }

    // MARK: Bottom bar

    /// Chapter buttons either side of the page slider. In right-to-left the whole row is
    /// mirrored, so "forward" is always the way the pages go.
    private var bottomBar: some View {
        VStack(spacing: 8) {
            if mode.isPaged { pageIndicator }
            HStack(spacing: 12) {
                if mode == .rightToLeft { nextButton } else { previousButton }
                if mode.isPaged, vm.pages.count > 1 { pageSlider } else { Spacer(minLength: 0) }
                if mode == .rightToLeft { previousButton } else { nextButton }
            }
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, Gutter.page)
        .padding(.bottom, 12)
    }

    private var previousButton: some View {
        chapterButton(to: vm.previousChapter, label: "Previous chapter", identifier: "readerPreviousChapter",
                      symbol: mode == .rightToLeft ? "chevron.right.to.line" : "chevron.left.to.line")
    }

    private var nextButton: some View {
        chapterButton(to: vm.nextChapter, label: "Next chapter", identifier: "readerNextChapter",
                      symbol: mode == .rightToLeft ? "chevron.left.to.line" : "chevron.right.to.line")
    }

    @ViewBuilder private func chapterButton(to chapter: Chapter?, label: String, identifier: String,
                                            symbol: String) -> some View {
        if let chapter {
            Button { open(chapter) } label: { chromeIcon(symbol, tint: Ink.primary) }
                .disabled(vm.isLoading)
                .accessibilityLabel(label)
                .accessibilityValue("Chapter \(chapter.number)")
                .accessibilityIdentifier(identifier)
        } else {
            // Keeps the slider centred at either end of the title.
            Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
        }
    }

    private var shownPage: Int {
        scrubbedPage ?? ReaderControls.sliderPage(current: currentPage, pageCount: vm.pages.count)
    }

    /// What the indicator names: the page, or both pages of a pair.
    private var shownPages: Range<Int> { spreads.group(of: shownPage) }

    private var pageSlider: some View {
        Slider(value: Binding(get: { Double(shownPage) }, set: { scrubbedPage = Int($0.rounded()) }),
               in: 0...Double(vm.pages.count - 1), step: 1) { isEditing in
            guard !isEditing else { return }
            if let page = scrubbedPage { currentPage = page }
            scrubbedPage = nil
        }
        .tint(Ink.seal)
        .environment(\.layoutDirection, mode == .rightToLeft ? .rightToLeft : .leftToRight)
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .background(Capsule().fill(reduceTransparency ? Ink.surface : Ink.surface.opacity(0.92)))
        .overlay(Capsule().strokeBorder(Ink.hairline, lineWidth: 1))
        .accessibilityLabel("Page")
        .accessibilityValue(ReaderAccessibility.pageIndicatorLabel(pages: shownPages, pageCount: vm.pages.count))
        .accessibilityAdjustableAction { direction in
            if let target = ReaderControls.step(forward: direction == .increment, current: shownPage, stops: spreads.starts) {
                currentPage = target
            }
        }
        .accessibilityIdentifier("readerPageSlider")
    }

    private var pageIndicator: some View {
        Text("\(shownPages.map { String($0 + 1) }.joined(separator: "–")) · \(vm.pages.count)")
            .font(.inkMeta(12, weight: .semibold))
            .foregroundStyle(Ink.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(reduceTransparency ? Ink.surface : Ink.surface.opacity(0.9)))
            .overlay(Capsule().strokeBorder(Ink.hairline, lineWidth: 1))
            // Matching this by its " · " text alone is ambiguous — the end-of-chapter marker
            // reads "End · N pages" and a chapter row can carry a middle dot too.
            .accessibilityIdentifier("readerPageIndicator")
            // The middle dot is typography, not speech (issue #90, checklist 6.4).
            .accessibilityLabel(ReaderAccessibility.pageIndicatorLabel(pages: shownPages, pageCount: vm.pages.count))
    }

    private var loadingState: some View {
        InkLoading("Fetching pages", caption: "Fetching pages")
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40)
    }

    // A quiet end-of-chapter marker: a seal tick and a plain label.
    private var endMark: some View {
        VStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(Ink.seal)
                .frame(width: 28, height: 4)
            Text("End · \(vm.pages.count) \(vm.pages.count == 1 ? "page" : "pages")")
                .font(.inkMeta(11, weight: .semibold))
                .foregroundStyle(Ink.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ReaderAccessibility.endMarkLabel(pageCount: vm.pages.count))
    }
}

// MARK: - Chapter list

/// Every chapter of the open title, scrolled to the one being read.
private struct ReaderChapterList: View {
    let chapters: [Chapter]
    let currentID: String
    let onPick: (Chapter) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List(chapters) { chapter in
                    let isCurrent = chapter.id == currentID
                    Button { isCurrent ? dismiss() : onPick(chapter) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Chapter \(chapter.number)")
                                    .font(.body.weight(isCurrent ? .bold : .regular))
                                    .foregroundStyle(isCurrent ? Ink.seal : Ink.primary)
                                if let title = chapter.title, !title.isEmpty {
                                    Text(title).font(.caption).foregroundStyle(Ink.secondary)
                                }
                            }
                            Spacer()
                            if isCurrent {
                                Image(systemName: "book.fill").foregroundStyle(Ink.seal).accessibilityHidden(true)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(isCurrent ? .isSelected : [])
                    .listRowBackground(Ink.surface)
                    .id(chapter.id)
                }
                .scrollContentBackground(.hidden)
                .background(Ink.background)
                .onAppear { proxy.scrollTo(currentID, anchor: .center) }
            }
            .navigationTitle("Chapters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.tint(Ink.seal) }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Zoomable page

/// One page, or a pair side by side, hosted inside a `ZoomableContainer`, which supplies native
/// UIScrollView pinch / pan / double-tap-to-point zoom. A pair zooms as one sheet. Image pages
/// retain their loading and retry phases; PDF pages use the reader's document session.
private struct ZoomablePages: View {
    struct Item: Identifiable {
        let index: Int
        let page: ReaderPage
        var id: Int { index }
    }

    let pages: [Item]
    let session: PDFDocumentSession
    let isRightToLeft: Bool
    let isActive: Bool
    let pageCount: Int
    let reportTarget: ImageLoadReportTarget?
    let pagePolicy: PageImagePolicy?
    let onWide: (Int) -> Void
    let onTap: (CGFloat?) -> Void

    @State private var reloadToken = 0
    @AppStorage(ReaderSettingsKey.cropBorders) private var cropBorders = false

    /// A pair keeps its borders: cut by different amounts, its two pages would not match in size.
    private var crops: Bool { cropBorders && pages.count == 1 }

    /// The hosted content is only replaced when this changes.
    private var contentID: String {
        pages.map { item in
            switch item.page {
            case .image(let url): return ImageCache.identity(for: url, pagePolicy: pagePolicy)
            case .pdf(let documentURL, let pageIndex): return "\(documentURL.absoluteString)#\(pageIndex)"
            }
        }.joined(separator: "|") + "-\(reloadToken)-\(crops)"
    }

    var body: some View {
        ZoomableContainer(isActive: isActive, contentID: contentID, onSingleTap: onTap) {
            // The first page is on the right when reading right-to-left. Set by order, not by
            // mirroring, which would also flip the art.
            CameraClearance {
                HStack(spacing: 0) {
                    ForEach(isRightToLeft ? pages.reversed() : pages) { item in
                        drawn(item.page, index: item.index)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment(of: item.index))
                    }
                }
            }
        }
        // A bare page is not a destination: without this the pager had nothing for
        // VoiceOver to land on, and no way to say where in the chapter it was — which
        // right-to-left, a *reversed* page order, makes worse (issue #90, checklist 6.5).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ReaderAccessibility.pageIndicatorLabel(pages: (pages.first?.index ?? 0)..<((pages.last?.index ?? 0) + 1),
                                                                   pageCount: pageCount))
    }

    /// A pair meets in the middle, as in an open book.
    private func alignment(of index: Int) -> Alignment {
        guard pages.count == 2 else { return .center }
        return (index == pages[0].index) == isRightToLeft ? .leading : .trailing
    }

    @ViewBuilder private func drawn(_ page: ReaderPage, index: Int) -> some View {
        switch page {
        case .image(let url):
            CachedAsyncImage(url: url, reportTarget: reportTarget, pagePolicy: pagePolicy, cropsBorders: crops) { phase in
                switch phase {
                case .success(let img):
                    img.resizable().scaledToFit()
                        .reportsPageAspect()
                        // Cropped, a tall page can end up wider than tall. That does not make it a spread.
                        .onGeometryChange(for: Bool.self) { $0.size.width > $0.size.height } action: { isWide in
                            if isWide, !crops { onWide(index) }
                        }
                case .empty:
                    Screentone()
                        .overlay(
                            Text(String(format: "%03d", index + 1))
                                .font(.inkMeta(13, weight: .semibold))
                                .foregroundStyle(Ink.tertiary)
                        )
                default:
                    Screentone(opacity: 0.5)
                        .overlay(PageRetry { reloadToken += 1 })
                }
            }
            .id(reloadToken)
        case .pdf(let documentURL, let pageIndex):
            if let pageRef = session.page(documentURL: documentURL, pageIndex: pageIndex) {
                let size = PDFPageGeometry.displayedSize(cropBox: pageRef.page.getBoxRect(.cropBox),
                                                        rotation: Int(pageRef.page.rotationAngle))
                PDFPageCanvas(page: pageRef)
                    .aspectRatio(size, contentMode: .fit)
                    .reportsPageAspect()
                    .onAppear { if size.width > size.height { onWide(index) } }
            } else {
                UndrawnPDFPage(index: index, pageCount: pageCount)
            }
        }
    }
}

// MARK: - Webtoon page

/// A single page in the continuous vertical reader. Owns its own reload token
/// so a failed page can be retried independently of the rest of the strip.
///
/// Also reports its own frame, which is what capture measures. The report carries whether
/// the image has decoded, because until then this is a 460pt placeholder and a fraction
/// measured against it would be *persisted* against a layout about to be replaced
/// (ADR-0014 decision 9, second amendment).
private struct WebtoonPage: View {
    let url: URL
    let index: Int
    let pageCount: Int
    let metrics: StripMetrics
    let reportTarget: ImageLoadReportTarget?
    let pagePolicy: PageImagePolicy?

    @State private var reloadToken = 0

    var body: some View {
        CachedAsyncImage(url: url, reportTarget: reportTarget, pagePolicy: pagePolicy) { phase in
            strip(for: phase)
                .modifier(WebtoonStripModifier(index: index, isDecoded: isDecoded(phase)))
        }
        .id(reloadToken)
        // Same reason as `ZoomablePage`: an unlabelled strip is nothing to land on. The
        // anchor grid underneath is layout machinery and stays out of the way (issue #90).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ReaderAccessibility.pageLabel(index: index, pageCount: pageCount))
    }

    @ViewBuilder private func strip(for phase: AsyncImagePhase) -> some View {
        switch phase {
        case .success(let img):
            img.resizable().scaledToFit().frame(maxWidth: .infinity)
        case .empty:
            placeholder
                .overlay(
                    Text(String(format: "%03d", index + 1))
                        .font(.inkMeta(13, weight: .semibold))
                        .foregroundStyle(Ink.tertiary)
                )
        default:
            Screentone(opacity: 0.5)
                .frame(height: 460)
                .overlay(PageRetry { reloadToken += 1 })
        }
    }

    @ViewBuilder private var placeholder: some View {
        if let aspect = metrics.pageAspects[index] {
            Screentone().aspectRatio(aspect, contentMode: .fit)
        } else {
            Screentone().frame(height: 460)
        }
    }

    private func isDecoded(_ phase: AsyncImagePhase) -> Bool {
        if case .success = phase { return true }
        return false
    }
}

/// Shares position reporting and addressable restore points across vertical strip rows.
/// `isDecoded` keeps capture from persisting placeholder geometry before an image resolves
/// (ADR-0014 decision 9, second amendment).
private struct WebtoonStripModifier: ViewModifier {
    let index: Int
    let isDecoded: Bool

    func body(content: Content) -> some View {
        content
            .background {
                GeometryReader { geo in
                    Color.clear.preference(
                        key: StripFramesKey.self,
                        value: [index: StripFrame(rect: geo.frame(in: .named(readerScrollSpace)),
                                                  isDecoded: isDecoded)]
                    )
                }
            }
            .overlay {
                // The addressable slices of this strip. The `VStack` inherits the strip's
                // measured height and `Color` is infinitely flexible, so this divides it into
                // N equal parts with no height arithmetic — and it keeps working as the height
                // changes underneath. `allowsHitTesting(false)` is not optional: the chrome
                // toggle is a tap gesture on an ancestor, and this overlay covers the whole
                // strip (ADR-0014 decision 9).
                VStack(spacing: 0) {
                    ForEach(0..<stripAnchorSlots, id: \.self) { slot in
                        Color.clear.id(StripAnchor(page: index, slot: slot))
                    }
                }
                .allowsHitTesting(false)
            }
    }
}

/// A vector page in the continuous reader. Its final aspect is known as soon as PDFKit opens it.
private struct WebtoonPDFPage: View {
    let documentURL: URL
    let pageIndex: Int
    let session: PDFDocumentSession
    let index: Int
    let pageCount: Int

    var body: some View {
        Group {
            if let page = session.page(documentURL: documentURL, pageIndex: pageIndex) {
                let size = PDFPageGeometry.displayedSize(cropBox: page.page.getBoxRect(.cropBox),
                                                        rotation: Int(page.page.rotationAngle))
                PDFPageCanvas(page: page)
                    .aspectRatio(size, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .modifier(WebtoonStripModifier(index: index, isDecoded: true))
            } else {
                UndrawnPDFPage(index: index, pageCount: pageCount)
                    .frame(height: 460)
                    .modifier(WebtoonStripModifier(index: index, isDecoded: false))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ReaderAccessibility.pageLabel(index: index, pageCount: pageCount))
    }
}

// MARK: - Undrawn PDF page

/// Stands in for a PDF page until the vector canvas exists (vector PDF design, Amendment 2
/// item 1). Unreachable in production while PDF imports default to `.raster`. Keeps the
/// page's VoiceOver label so a page element never loses it. No Retry: retrying can't draw it.
private struct UndrawnPDFPage: View {
    let index: Int
    let pageCount: Int

    var body: some View {
        Screentone(opacity: 0.5)
            .overlay(
                Text("Page could not be loaded")
                    .font(.inkMeta(11, weight: .semibold))
                    .foregroundStyle(Ink.secondary)
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(ReaderAccessibility.pageLabel(index: index, pageCount: pageCount))
    }
}

// MARK: - Retry affordance

/// Tappable failure placeholder for a page that couldn't load. A `Button` so its
/// tap wins over the reader's chrome-toggle tap gesture.
private struct PageRetry: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 22, weight: .semibold))
                Text("Retry")
                    .font(.inkMeta(11, weight: .semibold))
            }
            .foregroundStyle(Ink.secondary)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Interstitial Page

/// The card between two chapters. Also stands in for the advance trigger page, where it
/// carries a spinner: that index is what requested the chapter being loaded (ADR-0013).
private struct InterstitialPage: View {
    let chapter: Chapter
    let isNext: Bool
    let gap: ChapterGap?
    var isLoading: Bool = false
    /// In the pager a card is one more page, so a tap on it turns or shows the controls.
    var onTap: ((CGFloat?) -> Void)?

    var body: some View {
        VStack(spacing: 24) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(Ink.seal)
                .frame(width: 32, height: 4)

            VStack(spacing: 8) {
                Text(isNext ? "Next chapter" : "Previous chapter")
                    .font(.inkMeta(12, weight: .bold))
                    .foregroundStyle(Ink.tertiary)

                Text("Chapter \(chapter.number)")
                    .font(.inkDisplay(32))
                    .foregroundStyle(Ink.primary)

                if let title = chapter.title, !title.isEmpty {
                    Text(title)
                        .font(.title3.weight(.medium))
                        .foregroundStyle(Ink.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
            }

            if let gap {
                Label(gap.message, systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            if isLoading {
                VStack(spacing: 8) {
                    ProgressView().tint(Ink.seal)
                    Text("Loading pages")
                        .font(.inkMeta(10, weight: .semibold))
                        .foregroundStyle(Ink.tertiary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ReaderAccessibility.interstitialLabel(chapter: chapter, isNext: isNext, gap: gap,
                                                                  isLoading: isLoading))
        .background(Ink.background)
        .overlay {
            if let onTap {
                GeometryReader { card in
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture { (point: CGPoint) in onTap(point.x / max(card.size.width, 1)) }
                }
                .accessibilityHidden(true)
            }
        }
    }
}

/// Hides the chapter from VoiceOver while the closed book covers it. Plain `accessibilityHidden(false)`
/// is no answer for the rest of the time: it shows everything inside that hides itself, such as the
/// spacer beside the page slider. Only iOS 18 can leave those alone, and no older device folds.
private struct HiddenBehindClosedBook: ViewModifier {
    let isHidden: Bool

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.accessibilityHidden(true, isEnabled: isHidden)
        } else {
            content
        }
    }
}
