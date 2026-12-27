//
//  DownloadModels.swift
//  Etoki
//
//  What the app writes down about downloaded chapters, and the small rules about them (ADR-0034).
//

import Foundation

/// One chapter of one Listing. Exact ids only: a download never stands in for another Listing's
/// chapter, even one with the same number.
struct DownloadKey: Hashable, Codable, Sendable {
    let sourceID: String
    let mangaID: String
    let chapterID: String

    init(listing: ListingKey, chapterID: String) {
        sourceID = listing.sourceId
        mangaID = listing.mangaId
        self.chapterID = chapterID
    }

    var listing: ListingKey { ListingKey(sourceId: sourceID, mangaId: mangaID) }
}

/// `Chapter` as it is stored. `Chapter` itself is not Codable on purpose: it is a page's view of a
/// Source's answer, and this is a file format.
struct SavedChapterInfo: Codable, Equatable, Sendable {
    let id: String
    let number: String
    let title: String?
    let date: Date?
    let groups: [String]?

    init(_ chapter: Chapter) {
        id = chapter.id; number = chapter.number; title = chapter.title
        date = chapter.date; groups = chapter.groups
    }

    var chapter: Chapter { Chapter(id: id, number: number, title: title, date: date, groups: groups) }
}

/// `chapter.json`. Its presence, with every page it names, is what makes a folder a download.
struct SavedChapterManifest: Codable, Equatable, Sendable {
    static let currentFormat = 1
    var format = SavedChapterManifest.currentFormat
    let key: DownloadKey
    let chapter: SavedChapterInfo
    let pages: [String]
    let bytes: Int
    let savedAt: Date
}

/// `title.json`. It holds the Listing's whole chapter list, not only the saved ones, so that with no
/// network "next chapter" still names the real next one instead of skipping it.
struct SavedTitle: Codable, Equatable {
    var manga: Manga
    var sourceName: String
    var chapters: [SavedChapterInfo]

    var listing: ListingKey { ListingKey(manga) }
}

struct DownloadJob: Codable, Equatable, Identifiable {
    let key: DownloadKey
    let chapter: SavedChapterInfo
    /// Why it stopped, in the reader's words. `nil` while it is waiting its turn.
    var failure: String?

    var id: DownloadKey { key }
}

/// What a chapter row says about its download.
enum DownloadState: Equatable {
    case none, waiting, saved
    case downloading(done: Int, total: Int)
    case failed(String)

    var label: String? {
        switch self {
        case .none: return nil
        case .waiting: return "Waiting"
        case .downloading(_, 0): return "Downloading"
        case .downloading(let done, let total): return "Downloading \(done) of \(total)"
        case .saved: return "Downloaded"
        case .failed: return "Couldn't download"
        }
    }
}

/// Why the queue is standing still although it has work.
enum DownloadHold: Equatable {
    case offline, waitingForWiFi, lowDataMode, noSpace

    var message: String {
        switch self {
        case .offline: return "Waiting for a connection"
        case .waitingForWiFi: return "Waiting for Wi-Fi"
        case .lowDataMode: return "Waiting while Low Data Mode is on"
        case .noSpace: return "Not enough space. Free some up, then resume."
        }
    }
}

enum DownloadNetwork: Equatable, Sendable {
    case offline, wifi, mobile, lowData

    func hold(allowsMobileData: Bool) -> DownloadHold? {
        switch self {
        case .offline: return .offline
        case .lowData: return .lowDataMode
        case .mobile: return allowsMobileData ? nil : .waitingForWiFi
        case .wifi: return nil
        }
    }
}

enum DownloadError: LocalizedError, Equatable {
    case noSpace, notSaved

    var errorDescription: String? {
        switch self {
        case .noSpace: return "There isn't enough free space."
        case .notSaved: return "This chapter isn't saved on this device, and its source isn't available."
        }
    }
}

extension DownloadError: ClassifiedFailure {
    var isTransient: Bool { true }
}

/// Which chapters "Next 5 unread" and "All unread" mean: oldest first, one copy of each number (the
/// first the Source lists), nothing that is read, saved or already queued.
enum DownloadSelection {
    static func unread(in chapters: [Chapter], limit: Int? = nil,
                       isRead: (Chapter) -> Bool, isTaken: (Chapter) -> Bool) -> [Chapter] {
        var seen: Set<ChapterOrdinal> = Set(chapters.filter(isTaken).compactMap { ChapterOrdinal.parse($0.number) })
        let picked = sortChapters(chapters, descending: false).filter { chapter in
            guard !isRead(chapter), !isTaken(chapter) else { return false }
            guard let ordinal = ChapterOrdinal.parse(chapter.number) else { return true }
            return seen.insert(ordinal).inserted
        }
        return limit.map { Array(picked.prefix($0)) } ?? picked
    }
}
