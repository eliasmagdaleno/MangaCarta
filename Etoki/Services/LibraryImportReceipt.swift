//
//  LibraryImportReceipt.swift
//  Etoki
//
//  What the last import added, so it can be undone (ADR-0036). One small file: not in backups, and
//  deleted when one is restored, because it describes the library that was there before.
//

import Foundation

struct LibraryImportReceipt: Codable, Equatable {
    struct Title: Codable, Equatable {
        let listing: ListingKey
        let name: String
        let collectionID: String
        let addedAt: Date
        /// Exactly the marks the import made, by chapter id and number.
        let chapterIDs: [String]
        let chapterNumbers: [String]
        /// Marks the title already had. More than this plus ours means the reader marked some too.
        let otherMarkCount: Int
        /// How many Listings the title had once added. Another one since is the reader's doing.
        let listingCount: Int
        /// The title was new to the app, or its Listing was, so undoing takes that back too.
        let addedListing: Bool
        /// Set when the import told the app which MyAnimeList title this is.
        let recordedMALID: Int?

        var marks: Set<ReadMark> {
            Set(zip(chapterIDs, chapterNumbers).map {
                ReadMark(mangaId: listing.mangaId, chapterId: $0, chapterNumber: $1, sourceId: listing.sourceId)
            })
        }
    }

    /// One visit to the import page. Adding twice in a visit is still one import to undo.
    let run: UUID
    let date: Date
    var titles: [Title]
    var createdCollectionID: String?
}

struct LibraryImportReceiptFile {
    static let name = "library-import-receipt.json"

    let url: URL

    init(directory: URL) { url = directory.appendingPathComponent(Self.name) }

    func read() -> LibraryImportReceipt? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(LibraryImportReceipt.self, from: $0) }
    }

    func write(_ receipt: LibraryImportReceipt) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(receipt).write(to: url, options: .atomic)
    }

    func delete() { try? FileManager.default.removeItem(at: url) }
}
