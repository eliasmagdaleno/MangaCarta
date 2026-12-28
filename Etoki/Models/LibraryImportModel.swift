//
//  LibraryImportModel.swift
//  Etoki
//
//  The import page's state: read the list, look each title up on one Source, let the reader check
//  what was found, add what they accept (ADR-0036). Everything here is in memory and is gone when the
//  page closes. Only what the reader adds is kept.
//

import Foundation
import Combine

struct LibraryImportRow: Identifiable {
    enum State: Equatable {
        case waiting, searching
        /// The Source gave the same MyAnimeList id.
        case ready
        /// Something close was found, or the reader picked a result.
        case needsCheck
        case notFound
        /// The Source did not answer. Never shown as "not found".
        case couldNotCheck
        case alreadySaved
        case added
        /// The reader or the Source has said the match is a different title.
        case refused
    }

    enum Chapters {
        case notLoaded, loading, loaded([Chapter])
    }

    let title: LibraryImportList.Title
    var state: State = .waiting
    var choices: [AddSourceRow] = []
    var chosen: AddSourceRow?
    var chapters: Chapters = .notLoaded
    var isTicked = false
    /// For a Source whose list ends before the reader did.
    var marksAnyway = false

    var id: Int { title.id }
    var isOpen: Bool { state == .ready || state == .needsCheck }

    var loadedChapters: [Chapter]? {
        if case .loaded(let chapters) = chapters { return chapters }
        return nil
    }

    var marks: LibraryImportMarks? {
        loadedChapters.map { LibraryImportMarks.plan(chaptersRead: title.entry.chaptersRead, chapters: $0) }
    }

    var canBeAdded: Bool { isOpen && isTicked && chosen != nil && loadedChapters != nil }
}

@MainActor
final class LibraryImportModel: ObservableObject {
    enum ListState: Equatable {
        case notLoaded, loading, loaded(LibraryImportList), failed(String)
    }

    enum Step { case choose, check, done }

    enum SourceProblem: Equatable { case noSource, noSearch }

    struct SourceOption: Identifiable, Equatable {
        let id: String
        let name: String
    }

    /// A Source that fails this many titles in a row has stopped answering, so it is left alone.
    static let failuresBeforeStopping = 6

    @Published private(set) var list: ListState = .notLoaded
    @Published private(set) var step: Step = .choose
    @Published var statuses = LibraryImportStatus.selectedAtFirst
    @Published var sourceID: String?
    @Published private(set) var rows: [LibraryImportRow] = []
    @Published private(set) var isSearching = false
    @Published private(set) var isAdding = false
    @Published private(set) var stoppedAnswering = false
    @Published private(set) var problem: String?

    private let importer: LibraryImporter
    private let registry: SourceRegistry
    private let readList: () async throws -> MALList
    private let showsAdultContent: () -> Bool
    private let challengeActive: @Sendable () async -> Bool
    private let deadline: TimeInterval
    private let concurrency: Int
    private let run = UUID()
    private var positions: [Int: Int] = [:]
    private var searchTask: Task<Void, Never>?
    private var listTask: Task<Void, Never>?
    private var chapterTasks: [Int: Task<Void, Never>] = [:]
    private var failuresInARow = 0

    init(importer: LibraryImporter, registry: SourceRegistry, readList: @escaping () async throws -> MALList,
         showsAdultContent: @escaping () -> Bool = { AdultContentSetting.current() },
         challengeActive: @escaping @Sendable () async -> Bool = MALHubChallenge.isActive,
         deadline: TimeInterval = 15, concurrency: Int = 3) {
        self.importer = importer; self.registry = registry; self.readList = readList
        self.showsAdultContent = showsAdultContent; self.challengeActive = challengeActive
        self.deadline = deadline; self.concurrency = max(1, concurrency)
    }

    // MARK: - Choosing

    private var addedSources: [any MangaSource] {
        registry.visibleSources(includeAdult: showsAdultContent()).filter { $0.id != LocalSource.sourceID }
    }

    var sources: [SourceOption] {
        addedSources.filter(\.supportsSearch).map { SourceOption(id: $0.id, name: $0.name) }
    }

    var sourceProblem: SourceProblem? {
        if !sources.isEmpty { return nil }
        return addedSources.isEmpty ? .noSource : .noSearch
    }

    /// The Source to search: the reader's pick, else the one they browse with, else the first.
    var selectedSource: SourceOption? {
        let sources = sources
        return sources.first { $0.id == sourceID } ?? sources.first { $0.id == registry.activeSourceID } ?? sources.first
    }

    var chosenTitles: [LibraryImportList.Title] {
        guard case .loaded(let list) = list else { return [] }
        return list.titles.filter { statuses.contains($0.status) }
    }

    func toggle(_ status: LibraryImportStatus) { statuses.formSymmetricDifference([status]) }

    func loadList() async {
        guard sourceProblem == nil, listTask == nil else { return }
        let task = Task { await performLoad() }
        listTask = task
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        if listTask == task { listTask = nil }
    }

    private func performLoad() async {
        list = .loading
        do {
            let read = try await readList()
            guard !Task.isCancelled else { list = .notLoaded; return }
            list = .loaded(LibraryImportList(read, showAdultContent: showsAdultContent()))
        } catch is CancellationError {
            list = .notLoaded
        } catch MALRequestFailure.cancelled {
            list = .notLoaded
        } catch {
            list = .failed(Self.message(for: error))
        }
    }

    static func message(for error: Error) -> String {
        switch error as? MALRequestFailure {
        case .reauthorizationRequired: return "Please sign in to MyAnimeList again."
        case .accountBlocked: return "MyAnimeList declined the request. It may be busy. Wait a few minutes, then try again."
        case .transient: return "MyAnimeList could not be reached. Nothing was added."
        default: return "MyAnimeList sent something Etoki could not read. Nothing was added."
        }
    }

    /// Everything on the page belongs to one account and one adult-content answer.
    func reset() {
        stop()
        listTask?.cancel(); listTask = nil
        for task in chapterTasks.values { task.cancel() }
        chapterTasks = [:]
        list = .notLoaded; step = .choose; rows = []; positions = [:]; problem = nil; stoppedAnswering = false
    }

    // MARK: - Searching

    func startSearch() {
        guard let source = selectedSource, !isSearching else { return }
        sourceID = source.id
        let saved = importer.savedListings()
        rows = chosenTitles.map { title in
            var row = LibraryImportRow(title: title)
            if importer.isSaved(malID: title.id, in: saved) { row.state = .alreadySaved }
            return row
        }
        positions = Dictionary(uniqueKeysWithValues: rows.enumerated().map { ($1.id, $0) })
        step = .check
        resumeSearch()
    }

    /// Searches what is still waiting: the first run, or the rest after a stop.
    func resumeSearch() {
        guard !isSearching, let source = selectedSource, let mangaSource = registry.source(id: source.id) else { return }
        isSearching = true; stoppedAnswering = false; failuresInARow = 0
        searchTask = Task { [weak self] in
            await self?.search(on: mangaSource)
            guard let self else { return }
            isSearching = false; searchTask = nil
        }
    }

    func retryFailed() {
        guard !isSearching else { return }
        step = .check
        for index in rows.indices where rows[index].state == .couldNotCheck { rows[index].state = .waiting }
        resumeSearch()
    }

    func stop() { searchTask?.cancel() }

    /// Waits for the search under way, for tests.
    func searchFinished() async { await searchTask?.value }

    private func search(on source: any MangaSource) async {
        // A few workers share one queue: each takes the next waiting title until none are left.
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<concurrency {
                group.addTask { while let id = await self.takeNext() { await self.look(up: id, on: source) } }
            }
        }
        guard stoppedAnswering else { return }
        // Asked for nothing, but the reader still has to be told they were not checked.
        for index in rows.indices where rows[index].state == .waiting { rows[index].state = .couldNotCheck }
    }

    private func takeNext() -> Int? {
        guard !Task.isCancelled, !stoppedAnswering, let index = rows.firstIndex(where: { $0.state == .waiting }) else { return nil }
        rows[index].state = .searching
        return rows[index].id
    }

    private func look(up id: Int, on source: any MangaSource) async {
        guard let entry = row(id)?.title.entry else { return }
        let spellings = entry.spellings
        func grade(_ manga: Manga) -> AddSourceGrade {
            SourceMatchGrader.grade(referenceMALID: id, spellings: spellings, candidate: manga)
        }
        let publishesIDs = source.publishesExternalIds
        let search = SourceTitleSearch(registry: registry, showAdultContent: showsAdultContent(),
                                       challengeActive: challengeActive, deadline: deadline, concurrency: 1)
        let outcome = await search.search(spellings: entry.searchSpellings, sourceIDs: [source.id]) { found in
            // A Source that gives ids may still have the sure match under another name.
            found.contains { let grade = grade($0); return grade == .sameEntry || (!publishesIDs && grade == .likely) }
        }.first
        guard !Task.isCancelled else { return update(id) { $0.state = .waiting } }
        guard case .found(let mangas)? = outcome?.result else { return failed(id) }

        let saved = importer.savedListings()
        let choices = mangas.map { manga in
            AddSourceRow(manga: manga, sourceName: source.name, grade: grade(manga), matchedAlternateTitle: nil,
                         isAlreadyLinked: importer.isSaved(ListingKey(manga), in: saved),
                         wasRemovedEarlier: importer.contradicts(ListingKey(manga), malID: id), chapterCount: nil)
        }
        let verdict = SourceMatchVerdict.choose(from: choices) { !$0.wasRemovedEarlier }
        failuresInARow = 0
        switch verdict {
        case .none:
            update(id) { $0.state = .notFound }
        case .several:
            update(id) {
                $0.choices = choices.filter { ($0.grade == .sameEntry || $0.grade == .likely) && !$0.wasRemovedEarlier }
                $0.state = .needsCheck
            }
        case .sure(let key), .close(let key):
            guard let only = choices.first(where: { $0.id == key }) else { return }
            guard !only.isAlreadyLinked else { return update(id) { $0.state = .alreadySaved } }
            let isSure = only.grade == .sameEntry
            let chapters = await loadChapters(of: only.manga, on: source)
            guard !Task.isCancelled else { return update(id) { $0.state = .waiting } }
            guard let chapters else { return failed(id) }
            update(id) {
                $0.choices = [only]; $0.chosen = only; $0.chapters = .loaded(chapters)
                $0.state = isSure ? .ready : .needsCheck
                $0.isTicked = isSure
            }
        }
    }

    private func failed(_ id: Int) {
        update(id) { $0.state = .couldNotCheck }
        failuresInARow += 1
        if failuresInARow >= Self.failuresBeforeStopping { stoppedAnswering = true }
    }

    private func loadChapters(of manga: Manga, on source: any MangaSource) async -> [Chapter]? {
        try? await MALHubChapterCountLoader.chapters(of: ListingKey(manga), on: source, deadline: deadline,
                                                     challengeActive: challengeActive)
    }

    // MARK: - Checking

    func toggleTick(_ id: Int) {
        guard let row = row(id), row.isOpen, row.chosen != nil else { return }
        update(id) { $0.isTicked.toggle() }
    }

    /// Ticks every close match that has just one result.
    func tickAllChecked() {
        for index in rows.indices where rows[index].state == .needsCheck && rows[index].chosen != nil {
            rows[index].isTicked = true
        }
    }

    func setMarksAnyway(_ marks: Bool, for id: Int) { update(id) { $0.marksAnyway = marks } }

    /// The reader's own pick, from the results or from a search by hand.
    func pick(_ choice: AddSourceRow, for id: Int) {
        guard let row = row(id), row.isOpen || row.state == .notFound, choice.grade != .differentEntry,
              let source = registry.source(id: choice.manga.sourceId) else { return }
        guard !importer.isSaved(ListingKey(choice.manga), in: importer.savedListings()) else {
            return update(id) { $0.state = .alreadySaved; $0.isTicked = false }
        }
        update(id) {
            $0.chosen = choice; $0.state = .needsCheck; $0.isTicked = true; $0.marksAnyway = false
            $0.chapters = .loading
            if !$0.choices.contains(where: { $0.id == choice.id }) { $0.choices.append(choice) }
        }
        chapterTasks[id]?.cancel()
        chapterTasks[id] = Task { [weak self] in
            let chapters = await self?.loadChapters(of: choice.manga, on: source)
            guard let self, !Task.isCancelled, self.row(id)?.chosen?.id == choice.id else { return }
            update(id) {
                if let chapters { $0.chapters = .loaded(chapters) } else { $0.chapters = .notLoaded; $0.state = .couldNotCheck }
            }
            chapterTasks[id] = nil
        }
    }

    func chaptersLoaded(for id: Int) async { await chapterTasks[id]?.value }

    /// A search by hand for one title. `nil` when the Source did not answer.
    func searchByHand(_ text: String, for id: Int) async -> [AddSourceRow]? {
        guard let source = selectedSource, let entry = row(id)?.title.entry else { return [] }
        let search = SourceTitleSearch(registry: registry, showAdultContent: showsAdultContent(),
                                       challengeActive: challengeActive, deadline: deadline, concurrency: 1)
        guard case .found(let mangas)? = await search.search(spellings: [text], sourceIDs: [source.id]).first?.result
        else { return nil }
        return mangas.map { manga in
            let grade = importer.contradicts(ListingKey(manga), malID: id) ? AddSourceGrade.differentEntry
                : SourceMatchGrader.grade(referenceMALID: id, spellings: entry.spellings, candidate: manga)
            return AddSourceRow(manga: manga, sourceName: source.name, grade: grade, matchedAlternateTitle: nil,
                                isAlreadyLinked: false, wasRemovedEarlier: false, chapterCount: nil)
        }
    }

    // MARK: - Adding

    var addableCount: Int { rows.filter(\.canBeAdded).count }
    var checkedCount: Int { rows.filter { $0.state != .waiting && $0.state != .searching }.count }

    func count(_ state: LibraryImportRow.State) -> Int { rows.filter { $0.state == state }.count }

    /// Adds in small groups, so the page keeps moving and an interrupted import holds whole titles.
    func addTicked() async {
        guard !isAdding else { return }
        isAdding = true; problem = nil
        defer { isAdding = false }
        let ids = rows.filter(\.canBeAdded).map(\.id)
        for start in stride(from: 0, to: ids.count, by: 25) {
            let group = ids[start..<min(start + 25, ids.count)].compactMap(row)
            let accepted = group.compactMap { row -> LibraryImportAcceptance? in
                guard row.canBeAdded, let chosen = row.chosen, let chapters = row.loadedChapters, let marks = row.marks else { return nil }
                return LibraryImportAcceptance(malID: row.id, status: row.title.status, manga: chosen.manga, chapters: chapters,
                                               chaptersToMark: marks.chapters(markingAnyway: row.marksAnyway))
            }
            do {
                for (item, outcome) in zip(accepted, try importer.add(accepted, run: run)) {
                    update(item.malID) {
                        $0.isTicked = false
                        switch outcome {
                        case .added: $0.state = .added
                        case .alreadySaved: $0.state = .alreadySaved
                        case .refused: $0.state = .refused
                        }
                    }
                }
            } catch {
                problem = "Etoki could not save the import. Check that your device has free space."
                return
            }
            await Task.yield()
        }
        if !isSearching { step = .done }
    }

    func showResults() { if !isSearching { step = .done } }
    func backToChecking() { step = .check }

    // MARK: - Rows

    func row(_ id: Int) -> LibraryImportRow? { positions[id].map { rows[$0] } }

    private func update(_ id: Int, _ change: (inout LibraryImportRow) -> Void) {
        guard let index = positions[id], rows.indices.contains(index) else { return }
        change(&rows[index])
    }
}
