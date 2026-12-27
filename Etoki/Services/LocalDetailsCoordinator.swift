import Combine
import Foundation

/// Looks up imported titles on MyAnimeList and keeps what it finds beside them (ADR-0025
/// Amendment 3). Off until the reader agrees: a lookup sends the title's name.
///
/// What it finds is a guess. It fills in the page and the recommendations, and it never writes an
/// external id, links a Listing, merges Works or reaches progress sync. Only the reader's
/// confirmation does that, through `LocalMatchingCoordinator`.
@MainActor
final class LocalDetailsCoordinator: ObservableObject {
    typealias Search = (Work) async throws -> [MALEntityResolver.ScoredCandidate]
    typealias Fetch = @Sendable (Int) async throws -> MyAnimeListMangaDetail

    static let settingKey = "local.findDetails"
    /// A title that found nothing is asked about again after this long.
    static let retryAfter: TimeInterval = 14 * 24 * 60 * 60
    /// Same-named entries compared by author before giving up.
    private static let authorCheckLimit = 4
    private static let failureLimit = 3

    /// Nil until the reader has answered.
    @Published private(set) var isOn: Bool?
    @Published private(set) var searching: Set<String> = []

    private let defaults: UserDefaults
    private let details: LocalDetailsStore
    private let library: LibraryStore
    private let works: WorkStore
    private let matches: LocalMatchStore
    private let local: LocalLibraryStore
    private let search: Search
    private let fetch: Fetch
    private let now: () -> Date
    private var pass: Task<Void, Never>?
    /// Lets a stopped pass finish without clearing the one started after it.
    private var passID: UUID?
    private var needsAnotherPass = false
    private let pause: TimeInterval
    private var observers: Set<AnyCancellable> = []

    init(defaults: UserDefaults, details: LocalDetailsStore, library: LibraryStore, works: WorkStore,
         matches: LocalMatchStore, local: LocalLibraryStore, search: @escaping Search,
         fetch: @escaping Fetch, now: @escaping () -> Date = Date.init, pause: TimeInterval = 1) {
        self.pause = pause
        self.defaults = defaults; self.details = details; self.library = library; self.works = works
        self.matches = matches; self.local = local; self.search = search; self.fetch = fetch; self.now = now
        isOn = defaults.object(forKey: Self.settingKey) as? Bool
        // A new import, and a match made or undone, both change what there is to look up.
        library.$items.map { Set($0.filter { $0.sourceId == LocalSource.sourceID }.map(\.id)) }
            .removeDuplicates().dropFirst().sink { [weak self] _ in self?.start() }.store(in: &observers)
        matches.objectWillChange.sink { [weak self] in self?.start() }.store(in: &observers)
    }

    /// Ask once there is something to look up.
    var needsAnswer: Bool { isOn == nil && library.items.contains { $0.sourceId == LocalSource.sourceID } }

    func setOn(_ on: Bool) {
        isOn = on
        defaults.set(on, forKey: Self.settingKey)
        if on { start() }
    }

    /// Goes through the imported titles once, one at a time. Safe to call often: a title already
    /// answered costs nothing.
    func start() {
        guard pass == nil else { needsAnotherPass = true; return }
        let id = UUID()
        passID = id
        pass = Task { [weak self] in
            while let self, !Task.isCancelled {
                self.needsAnotherPass = false
                await self.runPass()
                if !self.needsAnotherPass { break }
            }
            if self?.passID == id { self?.pass = nil }
        }
    }

    func stop() {
        pass?.cancel()
        pass = nil
        passID = nil
    }

    /// For tests.
    func waitUntilIdle() async { while let pass { await pass.value } }

    /// Saves the reader's own title and author. Different words are a different question, so an
    /// earlier guess, and earlier refusals, no longer stand.
    func edit(_ mangaID: String, title: String, author: String, usesFileCover: Bool) async {
        func cleaned(_ text: String) -> String? {
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        }
        let items = await local.records(forMangaID: mangaID)
        let file = LocalFileCredits(items: items)
        // Text left as the file has it is not a correction.
        let title = cleaned(title).flatMap { $0 == file.title ? nil : $0 }
        let author = cleaned(author).flatMap { $0 == file.author ? nil : $0 }
        details.update(mangaID) { entry in
            if entry.title != title || entry.author != author {
                entry.title = title; entry.author = author
                entry.rejectedMALIDs = []
                entry.searchedFor = nil
                if confirmedMALID(mangaID) == nil { entry.found = nil }
            }
            entry.usesFileCover = usesFileCover
        }
        await registrar.refresh(mangaID: mangaID, in: local)
        if let title, let workID = workID(mangaID) { works.noteTitles([title], on: workID) }
        noteGenres(of: mangaID, items: items)
        start()
    }

    /// "Not this one": the same entry is never suggested for this title again.
    func reject(_ malID: Int, for mangaID: String) async {
        details.update(mangaID) { entry in
            entry.rejectedMALIDs.append(malID)
            entry.found = nil
            entry.searchedFor = nil
        }
        noteGenres(of: mangaID, items: await local.records(forMangaID: mangaID))
        start()
    }

    /// The MyAnimeList number to base recommendations on, for a Work nobody has confirmed.
    func suggestedMALID(for workID: WorkID) -> Int? {
        works.work(workID)?.listings.lazy.filter { $0.sourceId == LocalSource.sourceID }
            .compactMap { self.details[$0.mangaId]?.found?.malID }.first
    }

    // MARK: - One pass

    private var registrar: LocalImportRegistrar {
        LocalImportRegistrar(library: library, works: works, readingModes: nil, details: details)
    }

    private func runPass() async {
        let imports = await local.recordsByMangaID()
        var failures = 0
        for mangaID in library.items.filter({ $0.sourceId == LocalSource.sourceID }).map(\.id) {
            guard !Task.isCancelled else { return }
            do {
                try await process(mangaID, items: imports[mangaID] ?? [])
            } catch {
                // One bad title must not hold up the rest. Several means offline, or refused for
                // asking too often: the next start tries again.
                failures += 1
                if failures == Self.failureLimit { return }
            }
        }
    }

    private func process(_ mangaID: String, items: [LocalItemRecord]) async throws {
        guard !items.isEmpty, let workID = workID(mangaID), let work = works.work(workID) else { return }
        noteGenres(of: mangaID, items: items)

        // The reader matched it, so there is nothing to guess and nothing more to ask.
        if let confirmed = confirmedMALID(mangaID) {
            guard details[mangaID]?.found?.malID != confirmed else { return }
            let found = FoundDetails(try await fetch(confirmed))
            guard confirmedMALID(mangaID) == confirmed else { return }
            details.update(mangaID) { $0.found = found }
            return noteGenres(of: mangaID, items: items)
        }

        let query = LocalDetailsQuery(items: items, edits: details[mangaID])
        guard isOn == true, !query.titles.isEmpty, !isAnswered(query, for: mangaID) else { return }
        try await Task.sleep(nanoseconds: UInt64(pause * 1_000_000_000))
        guard isOn == true else { return }
        searching.insert(mangaID)
        defer { searching.remove(mangaID) }
        var question = work
        question.externalIds = ExternalIDs()
        question.knownTitles = query.titles
        let found = try await bestMatch(for: question, author: query.author,
                                        rejected: details[mangaID]?.rejectedMALIDs ?? [])
        // The reader may have edited, matched, deleted or switched this off while it ran.
        guard isOn == true, confirmedMALID(mangaID) == nil, self.workID(mangaID) != nil,
              query == LocalDetailsQuery(items: items, edits: details[mangaID]),
              found.map({ details[mangaID]?.rejectedMALIDs.contains($0.malID) != true }) ?? true else { return }
        details.update(mangaID) { $0.found = found; $0.searchedFor = query; $0.searchedAt = now() }
        noteGenres(of: mangaID, items: items)
    }

    private func isAnswered(_ query: LocalDetailsQuery, for mangaID: String) -> Bool {
        guard let entry = details[mangaID], entry.searchedFor == query, let at = entry.searchedAt else { return false }
        return entry.found != nil || now().timeIntervalSince(at) < Self.retryAfter
    }

    /// One clear entry, or nothing. Entries that share a name are told apart by author, and a
    /// lone entry by somebody else is refused.
    private func bestMatch(for work: Work, author: String?, rejected: [Int]) async throws -> FoundDetails? {
        let candidates = try await search(work).filter { !rejected.contains($0.malID) }
        guard let top = candidates.first else { return nil }
        let rivals = candidates.filter { top.score - $0.score < MALTitleMatcher().ambiguityMargin }
        if rivals.count == 1 {
            let found = FoundDetails(try await fetch(top.malID))
            return LocalDetailsMatch.authorsAgree(author, found.authors) == false ? nil : found
        }
        guard author != nil, rivals.count <= Self.authorCheckLimit else { return nil }
        var agreeing: [FoundDetails] = []
        for rival in rivals {
            let found = FoundDetails(try await fetch(rival.malID))
            if LocalDetailsMatch.authorsAgree(author, found.authors) == true { agreeing.append(found) }
        }
        return agreeing.count == 1 ? agreeing[0] : nil
    }

    /// Gives the recommender genres: the found ones, else the file's own, which need no network.
    /// Only for a Work that is nothing but imported files; a Source's own tags are better.
    private func noteGenres(of mangaID: String, items: [LocalItemRecord]) {
        guard let workID = workID(mangaID), let work = works.work(workID),
              work.listings.allSatisfy({ $0.sourceId == LocalSource.sourceID }) else { return }
        let genres = details[mangaID]?.found?.genres ?? LocalFileCredits(items: items).genres
        guard genres != (work.snapshot?.genres.map(\.name) ?? []) else { return }
        works.applyProvisionalSnapshot(tags: genres.map { Tag(id: nil, name: $0, group: nil) }, to: workID)
    }

    private func workID(_ mangaID: String) -> WorkID? {
        works.workId(for: ListingKey(sourceId: LocalSource.sourceID, mangaId: mangaID))
    }

    private func confirmedMALID(_ mangaID: String) -> Int? {
        guard let id = workID(mangaID), let record = matches.record(for: id), record.status == .confirmed else { return nil }
        return record.malID
    }
}

/// What the files themselves say.
struct LocalFileCredits: Equatable {
    let title: String
    let author: String
    let genres: [String]

    init(items: [LocalItemRecord]) {
        title = items.compactMap(\.comicInfo?.series).first ?? items.first?.title ?? ""
        author = items.compactMap(\.comicInfo?.writer).first ?? ""
        genres = items.compactMap(\.comicInfo).first { !$0.genres.isEmpty }?.genres ?? []
    }
}
