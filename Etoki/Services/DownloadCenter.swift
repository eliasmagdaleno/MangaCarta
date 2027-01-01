//
//  DownloadCenter.swift
//  Etoki
//
//  Downloaded chapters and the queue that makes them (ADR-0034). One chapter at a time, so one
//  Source at a time, and at most two pages at once. Pages come through `ImageCache.pageData`, the
//  reader's own path, so a Source's rules apply here exactly as they do when reading.
//
//  `kick()` is the only thing that starts or stops work. Everything that changes what may run —
//  a new job, the network, the reader's pause, a Source coming or going — changes state and calls it.
//

import Combine
import Foundation
import UIKit

@MainActor
final class DownloadCenter: ObservableObject {
    static let mobileDataKey = "downloads.mobileData"
    static let maximumAttempts = 3
    /// Chapters failing in a row before a Source's other chapters wait for the reader.
    static let failuresBeforeSourcePause = 3
    static let pagesAtOnce = 2

    struct Active: Equatable {
        let key: DownloadKey
        var done = 0
        var total = 0
    }

    /// Asks iOS for its short finishing time after the app is left. Replaced in tests.
    struct BackgroundTime {
        var begin: @MainActor (@escaping @MainActor () -> Void) -> Int
        var end: @MainActor (Int) -> Void

        static let system = BackgroundTime(
            begin: { expired in
                UIApplication.shared.beginBackgroundTask(withName: "Downloads") {
                    MainActor.assumeIsolated { expired() }
                }.rawValue
            },
            end: { UIApplication.shared.endBackgroundTask(UIBackgroundTaskIdentifier(rawValue: $0)) })
    }

    @Published private(set) var titles: [ListingKey: SavedTitle] = [:]
    @Published private(set) var saved: [DownloadKey: SavedChapterManifest] = [:]
    @Published private(set) var jobs: [DownloadJob] = []
    @Published private(set) var active: Active? {
        didSet { if active != nil { reportBackgroundRun() } }
    }
    @Published private(set) var isPaused = false
    @Published private(set) var hold: DownloadHold?
    /// Sources that kept failing. Their chapters wait until the reader resumes.
    @Published private(set) var pausedSources: Set<String> = []
    @Published var allowsMobileData: Bool {
        didSet {
            defaults.set(allowsMobileData, forKey: Self.mobileDataKey)
            kick()
        }
    }

    let policy: DownloadPolicy
    let files: DownloadFiles
    private let registry: SourceRegistry
    private let imageCache: ImageCache
    private let defaults: UserDefaults
    private let monitor: any DownloadNetworkMonitoring
    private let backgroundTime: BackgroundTime
    private let backgroundRun: (any DownloadBackgroundRunning)?
    private let sleep: @Sendable (Double) async throws -> Void
    private let now: () -> Date

    private var network: DownloadNetwork = .offline
    private var isOutOfSpace = false
    private var isSuspended = false
    private var isInBackground = false
    private var backgroundTask: Int?
    /// Set by the reader's own request only: iOS allows a background run for what someone just asked
    /// for, and a run stopped from the Lock Screen must not start itself again.
    private var wantsBackgroundRun = false
    private var chaptersEndedInRun = 0
    private var runHadFailure = false
    private var failuresInARow: [String: Int] = [:]
    private var work: Task<Void, Never>?
    /// Distinguishes this run from one that was cancelled and has not finished unwinding.
    private var workID = 0
    private var registryChanges: AnyCancellable?

    init(files: DownloadFiles, registry: SourceRegistry, imageCache: ImageCache,
         defaults: UserDefaults = .standard, policy: DownloadPolicy = .current,
         monitor: any DownloadNetworkMonitoring = DownloadNetworkMonitor(),
         backgroundTime: BackgroundTime = .system,
         backgroundRun: (any DownloadBackgroundRunning)? = nil,
         sleep: @escaping @Sendable (Double) async throws -> Void = { try await Task.sleep(for: .seconds($0)) },
         now: @escaping () -> Date = Date.init) {
        self.files = files
        self.registry = registry
        self.imageCache = imageCache
        self.defaults = defaults
        self.policy = policy
        self.monitor = monitor
        self.backgroundTime = backgroundTime
        self.backgroundRun = backgroundRun
        self.sleep = sleep
        self.now = now
        allowsMobileData = defaults.bool(forKey: Self.mobileDataKey)
        try? files.prepare()
        reload()
        let queue = files.loadQueue()
        jobs = queue.jobs.filter { saved[$0.key] == nil }
        isPaused = queue.isPaused
    }

    /// Starts watching the network and the installed Sources. Separate from `init` so building the
    /// graph starts nothing.
    func start() {
        guard registryChanges == nil else { return }
        monitor.start { [weak self] network in
            self?.network = network
            self?.kick()
        }
        registryChanges = registry.$sources.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            self?.kick()
        }
    }

    // MARK: - Asking

    /// Whether downloads can carry on for long after the app is left.
    var continuesInBackground: Bool { backgroundRun != nil }

    func canDownload(from sourceID: String) -> Bool { policy.allows(sourceID: sourceID) }

    func state(of chapter: Chapter, in listing: ListingKey) -> DownloadState {
        let key = DownloadKey(listing: listing, chapterID: chapter.id)
        if saved[key] != nil { return .saved }
        if let active, active.key == key { return .downloading(done: active.done, total: active.total) }
        guard let job = jobs.first(where: { $0.key == key }) else { return .none }
        return job.failure.map(DownloadState.failed) ?? .waiting
    }

    func savedChapters(of listing: ListingKey) -> [SavedChapterManifest] {
        saved.values.filter { $0.key.listing == listing }
    }

    /// Titles with at least one finished chapter, by name.
    var savedTitles: [SavedTitle] {
        let listings = Set(saved.keys.map(\.listing))
        return titles.values.filter { listings.contains($0.listing) }
            .sorted { $0.manga.title.localizedStandardCompare($1.manga.title) == .orderedAscending }
    }

    func bytes(of listing: ListingKey? = nil) -> Int {
        saved.values.reduce(0) { listing == nil || $1.key.listing == listing ? $0 + $1.bytes : $0 }
    }

    /// The chapter list kept for reading without a network: every chapter, not only the saved ones.
    func knownChapters(of listing: ListingKey) -> [Chapter] {
        savedChapters(of: listing).isEmpty ? [] : titles[listing]?.chapters.map(\.chapter) ?? []
    }

    func pages(for key: DownloadKey) -> [URL]? { saved[key].flatMap { files.pageURLs(for: $0) } }

    /// What to hand the reader for this title. Every screen that opens the reader asks here, so none
    /// can miss a saved chapter.
    /// - Parameter exactSource: refuse the active-Source fallback that legacy records get.
    func readerSource(for manga: Manga, exactSource: Bool = false) -> MangaSource? {
        let base = exactSource ? registry.source(id: manga.sourceId) : registry.source(for: manga)
        let listing = ListingKey(manga)
        guard !savedChapters(of: listing).isEmpty else { return base }
        return DownloadAwareSource(listing: listing, base: base,
                                   savedPages: { [weak self] in self?.pages(for: $0) },
                                   savedChapters: { [weak self] in self?.knownChapters(of: $0) ?? [] })
    }

    // MARK: - Changing

    func download(_ chapters: [Chapter], of manga: Manga, allChapters: [Chapter]) {
        let listing = ListingKey(manga)
        guard policy.allows(sourceID: listing.sourceId) else { return }
        let new = chapters.map { DownloadJob(key: DownloadKey(listing: listing, chapterID: $0.id), chapter: SavedChapterInfo($0)) }
            .filter { job in saved[job.key] == nil && !jobs.contains { $0.key == job.key } }
        let retried = Set(chapters.map { DownloadKey(listing: listing, chapterID: $0.id) })
        remember(SavedTitle(manga: manga, sourceName: registry.source(id: listing.sourceId)?.name ?? "",
                            chapters: allChapters.map(SavedChapterInfo.init)))
        for index in jobs.indices where retried.contains(jobs[index].key) { jobs[index].failure = nil }
        jobs += new
        pausedSources.remove(listing.sourceId)
        failuresInARow[listing.sourceId] = nil
        wantsBackgroundRun = true
        saveQueue()
        kick()
    }

    /// Keeps the stored chapter list current while the title is being looked at online.
    func noteChapters(_ chapters: [Chapter], of listing: ListingKey) {
        guard var title = titles[listing], !chapters.isEmpty else { return }
        let infos = chapters.map(SavedChapterInfo.init)
        guard title.chapters != infos else { return }
        title.chapters = infos
        remember(title)
    }

    func cancel(_ keys: Set<DownloadKey>) {
        jobs.removeAll { keys.contains($0.key) }
        if let active, keys.contains(active.key) { stopWork() }
        for key in keys { files.deletePartial(key) }
        dropUnusedTitles(Set(keys.map(\.listing)))
        saveQueue()
        kick()
    }

    func retry(_ keys: Set<DownloadKey>) {
        for index in jobs.indices where keys.contains(jobs[index].key) { jobs[index].failure = nil }
        for source in Set(keys.map(\.sourceID)) { failuresInARow[source] = nil }
        pausedSources.subtract(keys.map(\.sourceID))
        wantsBackgroundRun = true
        saveQueue()
        kick()
    }

    func pause() {
        isPaused = true
        saveQueue()
        kick()
    }

    func resume() {
        isPaused = false
        isOutOfSpace = false
        pausedSources = []
        failuresInARow = [:]
        wantsBackgroundRun = true
        saveQueue()
        kick()
    }

    func delete(_ keys: Set<DownloadKey>) throws {
        for key in keys {
            try files.deleteChapter(key)
            saved[key] = nil
        }
        dropUnusedTitles(Set(keys.map(\.listing)))
    }

    /// A title's finished and waiting chapters.
    func deleteTitle(_ listing: ListingKey) throws {
        cancel(Set(jobs.map(\.key).filter { $0.listing == listing }))
        try delete(Set(saved.keys.filter { $0.listing == listing }))
    }

    func deleteEverything() throws {
        jobs = []
        stopWork()
        updateBackgroundRun()
        defer { reload(); saveQueue() }
        try files.deleteAll()
    }

    // MARK: - The app coming and going

    func appBecameActive() {
        isInBackground = false
        isSuspended = false
        endBackgroundTime()
        // Also covers a launch before the first unlock, when none of the files could be read.
        reload()
        isOutOfSpace = false
        kick()
    }

    func appEnteredBackground() {
        isInBackground = true
        guard work != nil, backgroundTask == nil, backgroundRun?.isRunning != true else { return }
        backgroundTask = backgroundTime.begin { [weak self] in self?.suspend() }
    }

    /// iOS is about to stop the app: stop first, keeping the pages that are finished.
    private func suspend() {
        isSuspended = true
        stopWork()
        endBackgroundTime()
    }

    /// Starts, updates or ends the run iOS shows. Waiting for a connection does not end it: it says so,
    /// and iOS decides how long that may last.
    private func updateBackgroundRun() {
        guard let backgroundRun else { return }
        let waiting = jobs.filter(canRun).count
        if waiting == 0 || isPaused || isOutOfSpace || policy == .off {
            wantsBackgroundRun = false
            backgroundRun.end(success: !isOutOfSpace && !runHadFailure)
            return
        }
        if wantsBackgroundRun, work != nil, !isInBackground {
            wantsBackgroundRun = false
            if !backgroundRun.isHeld { begin(backgroundRun, waiting: waiting) }
        }
        reportBackgroundRun()
    }

    private func begin(_ backgroundRun: any DownloadBackgroundRunning, waiting: Int) {
        chaptersEndedInRun = 0
        runHadFailure = false
        backgroundRun.begin(runProgress(waiting: waiting), started: { [weak self] in self?.backgroundRunStarted() },
                            stopped: { [weak self] in self?.backgroundRunStopped() })
    }

    private func reportBackgroundRun() {
        guard let backgroundRun, backgroundRun.isHeld else { return }
        backgroundRun.report(runProgress(waiting: jobs.filter(canRun).count))
    }

    private func runProgress(waiting: Int) -> DownloadRunProgress {
        let part = active.map { $0.total > 0 ? Double($0.done) / Double($0.total) : 0 } ?? 0
        return DownloadRunProgress(finished: chaptersEndedInRun, waiting: waiting, part: part, hold: hold)
    }

    /// iOS may start the run late, after the short time has already ended.
    private func backgroundRunStarted() {
        endBackgroundTime()
        isSuspended = false
        kick()
    }

    /// With the app on screen the downloads simply carry on, as they do without a run.
    private func backgroundRunStopped() {
        if isInBackground { suspend() }
    }

    private func endBackgroundTime() {
        guard let task = backgroundTask else { return }
        backgroundTask = nil
        backgroundTime.end(task)
    }

    // MARK: - Running

    private func kick() {
        hold = isOutOfSpace ? .noSpace : network.hold(allowsMobileData: allowsMobileData)
        let mayRun = !isPaused && !isSuspended && hold == nil && policy != .off
        if let active, !mayRun || registry.source(id: active.key.sourceID) == nil { stopWork() }
        guard mayRun, work == nil, nextJob() != nil else {
            if work == nil { endBackgroundTime() }
            updateBackgroundRun()
            return
        }
        workID += 1
        let mine = workID
        work = Task { [weak self] in await self?.run(mine) }
        updateBackgroundRun()
    }

    private func stopWork() {
        work?.cancel()
        work = nil
        workID += 1
        active = nil
    }

    /// The oldest waiting chapter whose Source is here, allowed and not paused.
    private func nextJob() -> DownloadJob? { jobs.first(where: canRun) }

    private func canRun(_ job: DownloadJob) -> Bool {
        job.failure == nil && policy.allows(sourceID: job.key.sourceID)
            && !pausedSources.contains(job.key.sourceID) && registry.source(id: job.key.sourceID) != nil
    }

    private func run(_ mine: Int) async {
        while mine == workID, let job = nextJob() {
            active = Active(key: job.key)
            let result = await attempt(job, mine)
            guard mine == workID else { return }
            active = nil
            switch result {
            case .finished(let manifest):
                saved[job.key] = manifest
                jobs.removeAll { $0.key == job.key }
                failuresInARow[job.key.sourceID] = nil
                chaptersEndedInRun += 1
                saveQueue()
            case .outOfSpace:
                isOutOfSpace = true
                work = nil
                kick()
                return
            case .failed(let message):
                noteFailure(message, of: job.key)
            }
        }
        guard mine == workID else { return }
        work = nil
        kick()
    }

    private func noteFailure(_ message: String, of key: DownloadKey) {
        guard let index = jobs.firstIndex(where: { $0.key == key }) else { return }
        jobs[index].failure = message
        chaptersEndedInRun += 1
        runHadFailure = true
        failuresInARow[key.sourceID, default: 0] += 1
        if failuresInARow[key.sourceID, default: 0] >= Self.failuresBeforeSourcePause { pausedSources.insert(key.sourceID) }
        saveQueue()
    }

    private enum Outcome {
        case finished(SavedChapterManifest), outOfSpace, failed(String)
    }

    private func attempt(_ job: DownloadJob, _ mine: Int) async -> Outcome {
        var tries = 0
        while true {
            tries += 1
            do {
                return .finished(try await fetch(job, mine))
            } catch DownloadError.noSpace {
                return .outOfSpace
            } catch {
                let failure = DownloadFailure(error)
                guard mine == workID, let wait = failure.wait(afterTry: tries), tries < Self.maximumAttempts else {
                    return .failed(failure.message)
                }
                // Cancelled while waiting: `run` sees the new `workID` and drops this result.
                do { try await sleep(wait) } catch { return .failed(failure.message) }
            }
        }
    }

    private func fetch(_ job: DownloadJob, _ mine: Int) async throws -> SavedChapterManifest {
        guard files.hasRoom() else { throw DownloadError.noSpace }
        guard let live = registry.source(id: job.key.sourceID) else { throw DownloadError.notSaved }
        let source = (live as? ExtensionSource)?.withoutSiteChecks() ?? live
        // Asked for only now, because some Sources' addresses stop working after a few minutes.
        let urls = try await source.pageURLs(chapterId: job.key.chapterID, preferDataSaver: true)
        guard !urls.isEmpty else { throw ReaderError.noPages }
        try Task.checkCancellation()
        let names = DownloadFiles.pageNames(for: urls)
        let have = try files.beginPartial(job.key, pages: names)
        if mine == workID { active = Active(key: job.key, done: have.count, total: names.count) }
        let missing = zip(names, urls).filter { !have.contains($0.0) }
        let loader = PageLoader(cache: imageCache, files: files, key: job.key,
                                reportTarget: source.imageLoadReportTarget, policy: source.pageImagePolicy)
        try await withThrowingTaskGroup(of: Void.self) { group in
            var remaining = missing.makeIterator()
            for _ in 0..<min(Self.pagesAtOnce, max(1, source.imagePrefetchConcurrency)) {
                if let (name, url) = remaining.next() { group.addTask { try await loader.save(url, as: name) } }
            }
            while try await group.next() != nil {
                if mine == workID { active?.done += 1 }
                try Task.checkCancellation()
                if let (name, url) = remaining.next() { group.addTask { try await loader.save(url, as: name) } }
            }
        }
        try Task.checkCancellation()
        guard mine == workID else { throw CancellationError() }
        await saveCoverIfNeeded(for: job.key.listing, policy: source.coverImagePolicy)
        guard mine == workID else { throw CancellationError() }
        return try files.finish(job.key, chapter: job.chapter, pages: names, now: now())
    }

    /// For the Downloads page with no network. Losing it costs a picture, never the chapter.
    private func saveCoverIfNeeded(for listing: ListingKey, policy: PageImagePolicy?) async {
        guard files.coverURL(for: listing) == nil, let url = titles[listing]?.manga.coverURL,
              let data = try? await imageCache.pageData(for: url, pagePolicy: policy) else { return }
        try? files.saveCover(data, for: listing)
    }

    private struct PageLoader: Sendable {
        let cache: ImageCache
        let files: DownloadFiles
        let key: DownloadKey
        let reportTarget: ImageLoadReportTarget?
        let policy: PageImagePolicy?

        func save(_ url: URL, as name: String) async throws {
            let data = try await cache.pageData(for: url, reportTarget: reportTarget, pagePolicy: policy)
            try Task.checkCancellation()
            try files.writePage(data, named: name, of: key)
        }
    }

    // MARK: - Keeping the files and the lists together

    private func reload() {
        let contents = files.load()
        titles = contents.titles
        saved = contents.chapters
    }

    private func remember(_ title: SavedTitle) {
        titles[title.listing] = title
        try? files.save(title)
    }

    private func dropUnusedTitles(_ listings: Set<ListingKey>) {
        for listing in listings where savedChapters(of: listing).isEmpty && !jobs.contains(where: { $0.key.listing == listing }) {
            try? files.deleteTitle(listing)
            titles[listing] = nil
        }
    }

    private func saveQueue() { try? files.saveQueue(jobs, isPaused: isPaused) }
}

/// What a failed try means: the reader's sentence, and whether trying again can help.
struct DownloadFailure {
    let message: String
    private let canRetry: Bool
    private let advisedWait: Double?

    init(_ error: Error) {
        var retry = isTransientFailure(error)
        var wait: Double?
        switch error {
        case ExtensionSourceError.invocation(.interactionRequired):
            message = "This site wants to check you first. Open this chapter once, then try again."
            retry = false
        case ExtensionSourceError.rateLimited(let seconds):
            message = error.localizedDescription
            wait = seconds
        case ImageFetchError.rateLimited:
            message = "The source asked Etoki to slow down. Try again later."
            wait = 30
        case ImageFetchError.signInRequired:
            message = "Sign in to this server again."
            retry = false
        case ImageFetchError.destinationRefused:
            message = "Etoki couldn't load this chapter's pages safely."
            retry = false
        case let host as HostCapabilityError:
            // Its own message is for a Source's author, and its description is not a sentence.
            retry = host.code != .policyDenied
            message = retry ? "A page couldn't be loaded." : "Etoki couldn't load this chapter's pages safely."
        case is ImageFetchError:
            message = "A page couldn't be loaded."
        default:
            message = error.localizedDescription
        }
        canRetry = retry
        advisedWait = wait
    }

    /// Seconds before the next try, or `nil` when another try cannot help.
    func wait(afterTry tries: Int) -> Double? {
        guard canRetry else { return nil }
        let own = 2 * pow(4, Double(tries - 1))
        return min(max(own, advisedWait ?? 0), 300)
    }
}
