//
//  DownloadFiles.swift
//  Etoki
//
//  Downloaded chapters on disk (ADR-0034). The folders are the record: a chapter folder whose
//  `chapter.json` can be read, and whose pages are all there, is a finished download, and nothing
//  else is. A chapter is built under `.partial` and moved into place in one step.
//
//  Reading never deletes. Before the first unlock after a restart these files cannot be read, and a
//  sweep of "broken" folders at that moment would delete every download.
//

import CryptoKit
import Foundation

struct DownloadFiles: Sendable {
    /// Kept free at all times, so a long download never fills the device.
    static let spaceFloor: UInt64 = 500 * 1024 * 1024

    struct Contents {
        var titles: [ListingKey: SavedTitle] = [:]
        var chapters: [DownloadKey: SavedChapterManifest] = [:]
    }

    private struct QueueFile: Codable {
        var isPaused: Bool
        var jobs: [DownloadJob]
    }

    let root: URL
    private let availableCapacity: @Sendable (URL) throws -> UInt64

    init(root: URL, availableCapacity: @escaping @Sendable (URL) throws -> UInt64 = LocalLibraryStore.filesystemCapacity) {
        self.root = root
        self.availableCapacity = availableCapacity
    }

    private var files: FileManager { .default }
    private var partialRoot: URL { root.appendingPathComponent(".partial", isDirectory: true) }
    private var queueURL: URL { root.appendingPathComponent("queue.json") }

    /// Set on every launch: a folder that lost the flag would go into the reader's device backup.
    func prepare() throws {
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        var url = root
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }

    /// Free space that cannot be read counts as not enough.
    func hasRoom() -> Bool {
        guard let available = try? availableCapacity(root) else { return false }
        return available >= Self.spaceFloor
    }

    // MARK: - Names

    private static func hash(_ parts: [String]) -> String {
        // Length framing, so two different pairs of ids can never spell the same name.
        let text = parts.map { "\($0.utf8.count):\($0)" }.joined()
        return SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func titleFolder(_ listing: ListingKey) -> URL {
        root.appendingPathComponent(Self.hash([listing.sourceId, listing.mangaId]), isDirectory: true)
    }

    private func chapterFolder(_ key: DownloadKey) -> URL {
        titleFolder(key.listing).appendingPathComponent(Self.hash([key.chapterID]), isDirectory: true)
    }

    private func partialFolder(_ key: DownloadKey) -> URL {
        partialRoot.appendingPathComponent(Self.hash([key.sourceID, key.mangaID, key.chapterID]), isDirectory: true)
    }

    /// A page's file name: its place, then a mark of the address's last part. Some Sources put a new
    /// token in the address every time, so only that last part says whether it is the same page.
    static func pageNames(for urls: [URL]) -> [String] {
        urls.enumerated().map { index, url in
            String(format: "%04d-", index + 1) + hash([url.lastPathComponent]).prefix(12)
        }
    }

    // MARK: - Reading

    func load() -> Contents {
        var contents = Contents()
        for folder in subfolders(of: root) {
            guard let title: SavedTitle = decode(folder.appendingPathComponent("title.json")),
                  folder.lastPathComponent == titleFolder(title.listing).lastPathComponent else { continue }
            contents.titles[title.listing] = title
            for chapter in subfolders(of: folder) {
                guard let manifest = manifest(in: chapter), manifest.key.listing == title.listing,
                      chapter.lastPathComponent == chapterFolder(manifest.key).lastPathComponent else { continue }
                contents.chapters[manifest.key] = manifest
            }
        }
        return contents
    }

    private func manifest(in folder: URL) -> SavedChapterManifest? {
        guard let manifest: SavedChapterManifest = decode(folder.appendingPathComponent("chapter.json")),
              manifest.format == SavedChapterManifest.currentFormat, !manifest.pages.isEmpty,
              let names = try? files.contentsOfDirectory(atPath: folder.path),
              Set(manifest.pages).isSubset(of: names) else { return nil }
        return manifest
    }

    /// The pages of a finished download, or `nil` when any of them is gone.
    func pageURLs(for manifest: SavedChapterManifest) -> [URL]? {
        let folder = chapterFolder(manifest.key)
        guard self.manifest(in: folder) != nil else { return nil }
        return manifest.pages.map { folder.appendingPathComponent($0) }
    }

    func coverURL(for listing: ListingKey) -> URL? {
        let url = titleFolder(listing).appendingPathComponent("cover")
        return files.fileExists(atPath: url.path) ? url : nil
    }

    // MARK: - Writing

    func save(_ title: SavedTitle) throws {
        let folder = titleFolder(title.listing)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try write(JSONEncoder().encode(title), to: folder.appendingPathComponent("title.json"))
    }

    func saveCover(_ data: Data, for listing: ListingKey) throws {
        try write(data, to: titleFolder(listing).appendingPathComponent("cover"))
    }

    /// Opens the working folder for a chapter and returns the pages it already has. Pages kept from
    /// an earlier try count only if the Source still answers with the same pages in the same order.
    func beginPartial(_ key: DownloadKey, pages: [String]) throws -> Set<String> {
        let folder = partialFolder(key)
        let list = folder.appendingPathComponent("pages.json")
        if let earlier: [String] = decode(list), earlier == pages {
            return Set((try? files.contentsOfDirectory(atPath: folder.path)) ?? []).intersection(pages)
        }
        try? files.removeItem(at: folder)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try write(JSONEncoder().encode(pages), to: list)
        return []
    }

    func writePage(_ data: Data, named name: String, of key: DownloadKey) throws {
        guard hasRoom() else { throw DownloadError.noSpace }
        try write(data, to: partialFolder(key).appendingPathComponent(name))
    }

    /// The one step that turns a working folder into a download.
    func finish(_ key: DownloadKey, chapter: SavedChapterInfo, pages: [String], now: Date) throws -> SavedChapterManifest {
        let folder = partialFolder(key)
        let bytes = try pages.reduce(0) { total, name in
            let values = try folder.appendingPathComponent(name).resourceValues(forKeys: [.fileSizeKey])
            return total + (values.fileSize ?? 0)
        }
        let manifest = SavedChapterManifest(key: key, chapter: chapter, pages: pages, bytes: bytes, savedAt: now)
        try write(JSONEncoder().encode(manifest), to: folder.appendingPathComponent("chapter.json"))
        try? files.removeItem(at: folder.appendingPathComponent("pages.json"))
        let destination = chapterFolder(key)
        if files.fileExists(atPath: destination.path) { try files.removeItem(at: destination) }
        try files.createDirectory(at: titleFolder(key.listing), withIntermediateDirectories: true)
        try files.moveItem(at: folder, to: destination)
        return manifest
    }

    // MARK: - Deleting

    func deleteChapter(_ key: DownloadKey) throws {
        try removeIfPresent(chapterFolder(key))
    }

    func deletePartial(_ key: DownloadKey) {
        try? removeIfPresent(partialFolder(key))
    }

    func deleteTitle(_ listing: ListingKey) throws {
        try removeIfPresent(titleFolder(listing))
    }

    /// Everything, including folders no list shows, such as one with a damaged `chapter.json`.
    func deleteAll() throws {
        for url in try files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
            try files.removeItem(at: url)
        }
    }

    // MARK: - Queue

    func loadQueue() -> (jobs: [DownloadJob], isPaused: Bool) {
        guard let queue: QueueFile = decode(queueURL) else { return ([], false) }
        return (queue.jobs, queue.isPaused)
    }

    func saveQueue(_ jobs: [DownloadJob], isPaused: Bool) throws {
        try write(JSONEncoder().encode(QueueFile(isPaused: isPaused, jobs: jobs)), to: queueURL)
    }

    // MARK: - Helpers

    private func subfolders(of folder: URL) -> [URL] {
        let urls = (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey],
                                                   options: .skipsHiddenFiles)) ?? []
        return urls.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    }

    private func decode<Value: Decodable>(_ url: URL) -> Value? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private func write(_ data: Data, to url: URL) throws {
        do { try data.write(to: url, options: .atomic) } catch let error as CocoaError where error.code == .fileWriteOutOfSpace {
            throw DownloadError.noSpace
        }
    }

    private func removeIfPresent(_ url: URL) throws {
        guard files.fileExists(atPath: url.path) else { return }
        try files.removeItem(at: url)
    }
}
