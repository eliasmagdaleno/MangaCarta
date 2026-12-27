//
//  MissingChapterFinder.swift
//  Etoki
//
//  Finds the chapters a title's usual Source skips on the title's other linked Sources (ADR-0035). It asks
//  only when there is a hole, only Sources the reader linked and can see, and never keeps a screen waiting.
//

import Foundation
import SwiftUI

@MainActor
protocol MissingChapterFinding: AnyObject {
    func find(for usual: ListingKey, in chapters: [Chapter]) async -> ChapterFills
    /// The Source that serves one Listing's chapters and nothing else, or `nil` when it cannot be used now.
    func source(for listing: ListingKey) -> MangaSource?
}

@MainActor
final class MissingChapterFinder: MissingChapterFinding {
    /// How long a Source that failed is left alone.
    static let retryAfter: TimeInterval = 5 * 60

    private let works: WorkStore
    private let registry: SourceRegistry
    private let fulfillment: FulfillmentCoordinator
    private let lists: ListingCountCache
    private let downloads: DownloadCenter
    private let patience: TimeInterval
    private let now: () -> Date

    private var asking: [ListingKey: Task<Void, Never>] = [:]
    private var failed: [ListingKey: Date] = [:]

    init(works: WorkStore, registry: SourceRegistry, fulfillment: FulfillmentCoordinator, lists: ListingCountCache,
         downloads: DownloadCenter, patience: TimeInterval = 10, now: @escaping () -> Date = Date.init) {
        self.works = works
        self.registry = registry
        self.fulfillment = fulfillment
        self.lists = lists
        self.downloads = downloads
        self.patience = patience
        self.now = now
    }

    func find(for usual: ListingKey, in chapters: [Chapter]) async -> ChapterFills {
        guard !ChapterGap.all(in: chapters, sourceID: usual.sourceId).isEmpty else { return ChapterFills() }
        await wait(for: others(than: usual).compactMap(ask))
        // Read again: the reader may have removed a Source or hidden adult ones while it answered.
        let candidates = others(than: usual).compactMap { listing -> ChapterFills.Candidate? in
            let list = lists.chapters(for: listing, now: now()) ?? downloads.knownChapters(of: listing)
            guard !list.isEmpty, let source = registry.source(id: listing.sourceId) else { return nil }
            return ChapterFills.Candidate(listing: listing, sourceName: source.name, chapters: list)
        }
        return ChapterFills.plan(for: chapters, of: usual, from: candidates)
    }

    func source(for listing: ListingKey) -> MangaSource? {
        guard let source = registry.source(id: listing.sourceId), !registry.isHidden(source) else { return nil }
        return downloads.readerSource(forExactly: listing)
    }

    /// Whether two Listings are still copies of one title.
    func areLinked(_ one: ListingKey, _ other: ListingKey) -> Bool {
        guard let work = works.workId(for: one) else { return false }
        return works.workId(for: other) == work
    }

    /// Everything a Listing is known to have, so that downloading one filled chapter keeps the whole list with it.
    func wholeList(of listing: ListingKey) -> [Chapter] {
        lists.chapters(for: listing, now: now()) ?? downloads.knownChapters(of: listing)
    }

    // MARK: - Asking

    /// The title's other Listings that may be used, best first.
    private func others(than usual: ListingKey) -> [ListingKey] {
        guard let work = works.workId(for: usual), let mine = registry.source(id: usual.sourceId) else { return [] }
        return fulfillment.candidates(for: work, now: now()).map(\.key).filter { listing in
            guard listing.sourceId != usual.sourceId, listing.sourceId != LocalSource.sourceID,
                  !listing.sourceId.hasPrefix("server:"),
                  let source = registry.source(id: listing.sourceId) else { return false }
            return !registry.isHidden(source) && SourceLanguageSetting.matches(source.readingLanguage, mine.readingLanguage)
        }
    }

    /// The request for a Listing's chapters, or `nil` when none is needed. Two screens share one request.
    private func ask(_ listing: ListingKey) -> Task<Void, Never>? {
        if let running = asking[listing] { return running }
        guard lists.chapters(for: listing, now: now()) == nil, let source = registry.source(id: listing.sourceId)
        else { return nil }
        if let last = failed[listing], now().timeIntervalSince(last) < Self.retryAfter { return nil }
        // Nobody asked for this request, so it must not put a site check in front of the reader.
        let quiet: any MangaSource = (source as? ExtensionSource)?.withoutSiteChecks() ?? source
        let language = source.readingLanguage
        let task = Task { [weak self] in
            let chapters = try? await quiet.chapters(mangaId: listing.mangaId)
            guard let self else { return }
            asking[listing] = nil
            guard let chapters else { return failed[listing] = now() }
            failed[listing] = nil
            // The reader changed this Source's language meanwhile: these are the old language's chapters.
            guard registry.source(id: listing.sourceId)?.readingLanguage == language else { return }
            lists.record(chapters, for: listing, now: now())
        }
        asking[listing] = task
        return task
    }

    /// Until every request ends or patience runs out. The requests go on, and a late answer is kept for next time.
    private func wait(for requests: [Task<Void, Never>]) async {
        guard !requests.isEmpty else { return }
        let (ended, signal) = AsyncStream.makeStream(of: Void.self)
        let patience = patience
        let all = Task {
            for request in requests { await request.value }
            signal.finish()
        }
        let limit = Task {
            try? await Task.sleep(for: .seconds(patience))
            signal.finish()
        }
        for await _ in ended {}
        all.cancel()
        limit.cancel()
    }
}

private struct MissingChapterFinderKey: EnvironmentKey {
    static let defaultValue: MissingChapterFinder? = nil
}

extension EnvironmentValues {
    /// `nil` only in previews, where nothing is filled.
    var missingChapters: MissingChapterFinder? {
        get { self[MissingChapterFinderKey.self] }
        set { self[MissingChapterFinderKey.self] = newValue }
    }
}
