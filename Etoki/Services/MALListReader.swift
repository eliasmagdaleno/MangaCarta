//
//  MALListReader.swift
//  Etoki
//
//  Reads the signed-in reader's whole MyAnimeList manga list, for an import they asked for
//  (ADR-0036). Read-only, one page at a time, and kept in memory only.
//

import Foundation

/// One title on the reader's list, with what an import needs to know about it.
struct MALListEntry: Equatable, Sendable {
    let malID: Int
    let title: String
    let alternativeTitles: MyAnimeListManga.AlternativeTitles?
    let coverURL: URL?
    /// `manga`, `manhwa`, `light_novel` and so on, in MyAnimeList's spelling.
    let mediaType: String?
    /// 0 and `nil` both mean MyAnimeList does not know.
    let totalChapters: Int?
    let nsfw: MALNSFW?
    let status: String
    let chaptersRead: Int
}

struct MALListPage: Equatable, Sendable {
    let entries: [MALListEntry]
    let hasMore: Bool
}

struct MALList: Equatable, Sendable {
    let entries: [MALListEntry]
    /// The list is longer than one import reads.
    let isCutShort: Bool
}

struct MALListReader: Sendable {
    static let pageSize = 500
    static let maximumTitles = 10_000
    static let maximumReplyBytes = 10 * 1024 * 1024

    let page: @Sendable (_ offset: Int, _ limit: Int) async throws -> MALListPage

    /// All or nothing: a page that fails throws, so a list with a hole in it is never offered.
    func read() async throws -> MALList {
        var entries: [MALListEntry] = []
        var seen = Set<Int>()
        var offset = 0
        while offset < Self.maximumTitles {
            try Task.checkCancellation()
            let page = try await page(offset, Self.pageSize)
            entries += page.entries.filter { seen.insert($0.malID).inserted }
            // An empty page that promises more would never end.
            guard page.hasMore, !page.entries.isEmpty else { return MALList(entries: entries, isCutShort: false) }
            offset += Self.pageSize
        }
        return MALList(entries: entries, isCutShort: true)
    }
}

/// The transport for the list. It keeps nothing on disk, stops at the size limit while the reply is
/// still arriving, and does not follow redirects, which could carry the sign-in somewhere else.
struct MALListTransport: MALHTTPTransport {
    private let fetcher: any URLSessionDataFetching

    init(fetcher: any URLSessionDataFetching = URLSessionDataFetcher(
        configuration: .ephemeral, redirectHandler: { _ in nil }, maxResponseBytes: MALListReader.maximumReplyBytes)) {
        self.fetcher = fetcher
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let result = try await fetcher.fetch(request)
        guard let response = result.response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (result.data, response)
    }
}
