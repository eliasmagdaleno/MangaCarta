//
//  DownloadAwareSource.swift
//  Etoki
//
//  The Source the reader is given when a title has saved chapters (ADR-0034). A saved chapter comes
//  from its files, with no network and no image-load report; anything else goes to the real Source,
//  if there is one. Built only by `DownloadCenter.readerSource(for:registry:)`.
//

import Foundation

struct DownloadAwareSource: MangaSource, VectorPageProviding {
    let listing: ListingKey
    /// `nil` when the Source is disabled, removed or not installed.
    let base: MangaSource?
    let savedPages: @MainActor @Sendable (DownloadKey) -> [URL]?
    let savedChapters: @MainActor @Sendable (ListingKey) -> [Chapter]

    var id: String { base?.id ?? listing.sourceId }
    var name: String { base?.name ?? "" }
    var pageImagePolicy: PageImagePolicy? { base?.pageImagePolicy }
    var imageLoadReportTarget: ImageLoadReportTarget? { base?.imageLoadReportTarget }
    var imagePrefetchConcurrency: Int { base?.imagePrefetchConcurrency ?? 5 }

    func pageReferences(chapterId: String) async throws -> [ReaderPage] {
        if let saved = await savedPages(DownloadKey(listing: listing, chapterID: chapterId)) {
            return saved.map(ReaderPage.image)
        }
        guard let base else { throw DownloadError.notSaved }
        if let provider = base as? VectorPageProviding { return try await provider.pageReferences(chapterId: chapterId) }
        return try await base.pageURLs(chapterId: chapterId, preferDataSaver: true).map(ReaderPage.image)
    }

    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] {
        if let saved = await savedPages(DownloadKey(listing: listing, chapterID: chapterId)) { return saved }
        guard let base else { throw DownloadError.notSaved }
        return try await base.pageURLs(chapterId: chapterId, preferDataSaver: preferDataSaver)
    }

    /// The live list, or the one kept with the downloads when the Source cannot answer.
    func chapters(mangaId: String) async throws -> [Chapter] {
        do {
            guard let base else { throw DownloadError.notSaved }
            return try await base.chapters(mangaId: mangaId)
        } catch {
            let saved = await savedChapters(listing)
            guard !saved.isEmpty else { throw error }
            return saved
        }
    }

    func mangaDetail(id: String) async throws -> MangaDetail { try await real().mangaDetail(id: id) }
    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] {
        try await real().search(title: title, limit: limit, offset: offset)
    }
    func popular(limit: Int, offset: Int) async throws -> [Manga] {
        try await real().popular(limit: limit, offset: offset)
    }

    private func real() throws -> MangaSource {
        guard let base else { throw DownloadError.notSaved }
        return base
    }
}
