import Foundation

enum UpdateFreshness: Codable, Equatable {
    case notChecked
    case refreshing
    case fresh
    case stale
    case partialFailure
}

struct WorkUpdateSummary: Codable, Identifiable, Equatable {
    let id: WorkID
    let displayManga: Manga
    let unreadChapterCount: Int
    let newlyDiscoveredCount: Int
    let newestDiscoveryAt: Date?
    let lastSuccessfulCheck: Date?
    let freshness: UpdateFreshness
    let recoverySummaries: [String]
    let isMuted: Bool
    /// The highest newly discovered chapter, as "5" or "10.5". Nil when nothing is new.
    var newestNewChapter: String?
}

extension WorkUpdateSummary {
    /// The row as one spoken sentence (issue #90).
    ///
    /// It says everything the row draws, plus the unread count and Muted, which the row does
    /// not have room for.
    var accessibilityLabel: String {
        var parts = [displayManga.title]
        if let newestChapterText { parts.append(newestChapterText) }
        parts.append(unreadChapterText)
        if newlyDiscoveredCount > 0 {
            parts.append(newlyDiscoveredCount == 1
                         ? "1 new chapter"
                         : "\(newlyDiscoveredCount) new chapters")
        }
        if isMuted { parts.append("Muted") }
        return parts.joined(separator: ", ")
    }

    /// The row's subtitle, shared with the spoken sentence so the two cannot drift apart.
    var newestChapterText: String? {
        newestNewChapter.map { "Chapter \($0) is out" }
    }

    var unreadChapterText: String {
        unreadChapterCount == 1 ? "1 unread chapter" : "\(unreadChapterCount) unread chapters"
    }
}

enum LibraryUpdatesPresentation {
    @MainActor
    static func summaries(works: WorkStore,
                          library: LibraryStore,
                          history: HistoryStore,
                          updates: UpdateStateStore,
                          registry: SourceRegistry? = nil,
                          isRefreshing: Bool? = nil,
                          now: Date = .now) -> [WorkUpdateSummary] {
        let sourceRegistry = registry ?? .shared
        // This runs at launch, so a saved title that is somehow listed twice must not trap here.
        let saved = Dictionary(library.items.map { item in
            (ListingKey(sourceId: item.sourceId ?? LegacySourceID.unattributed, mangaId: item.id), item)
        }, uniquingKeysWith: { first, _ in first })

        return works.allWorkIds().compactMap { workId -> WorkUpdateSummary? in
            guard let work = works.work(workId),
                  let listing = work.listings.first(where: { saved[$0] != nil }),
                  let item = saved[listing] else { return nil }
            let state = updates.state(for: workId) ?? WorkUpdateState()
            let readOrdinals = history.readOrdinals(forListings: work.listings)
            let recovery: [String] = state.listings.compactMap { element -> String? in
                let (listing, check) = element
                guard check.consecutiveFailures > 0 else { return nil }
                return sourceRegistry.source(id: listing.sourceId)?.name ?? listing.sourceId
            }.sorted()
            let refreshing = isRefreshing ?? library.isRefreshing
            return WorkUpdateSummary(
                id: work.id,
                displayManga: Manga(id: listing.mangaId, sourceId: listing.sourceId,
                                    title: item.title, description: "", status: "unknown",
                                    year: nil, coverURL: item.coverURL,
                                    malId: work.externalIds.mal),
                unreadChapterCount: state.frontier.known.subtracting(readOrdinals).count,
                newlyDiscoveredCount: state.newlyDiscovered.count,
                newestDiscoveryAt: state.newestDiscoveryAt,
                lastSuccessfulCheck: state.lastSuccessfulCheck,
                freshness: freshness(for: state, isRefreshing: refreshing, now: now),
                recoverySummaries: recovery,
                isMuted: state.isMuted,
                newestNewChapter: state.newlyDiscovered.max()?.value.description
            )
        }.sorted { lhs, rhs in
            if lhs.newestDiscoveryAt != rhs.newestDiscoveryAt {
                return (lhs.newestDiscoveryAt ?? .distantPast) > (rhs.newestDiscoveryAt ?? .distantPast)
            }
            return lhs.displayManga.title.localizedStandardCompare(rhs.displayManga.title) == .orderedAscending
        }
    }

    static func freshness(for state: WorkUpdateState,
                          isRefreshing: Bool,
                          now: Date = .now) -> UpdateFreshness {
        guard state.hasBaseline else { return .notChecked }
        if isRefreshing { return .refreshing }
        if state.listings.values.contains(where: { $0.consecutiveFailures > 0 }) {
            return .partialFailure
        }
        guard let checked = state.lastSuccessfulCheck else { return .stale }
        return now.timeIntervalSince(checked) <= UpdateTuning.freshWindow ? .fresh : .stale
    }

    /// What the Library says once a refresh ends. It reads the same failures as the Updates notice,
    /// so a title still waiting after an earlier failure counts as not checked.
    static func refreshResult(_ summaries: [WorkUpdateSummary]) -> (message: String, succeeded: Bool) {
        summaries.allSatisfy(\.recoverySummaries.isEmpty)
            ? ("Library updated", true)
            : ("Some titles couldn't be checked", false)
    }

    static func homeSummaries(_ summaries: [WorkUpdateSummary]) -> [WorkUpdateSummary] {
        Array(summaries.prefix(UpdateTuning.homeSummaryLimit))
    }
}
