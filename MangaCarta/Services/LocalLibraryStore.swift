import CryptoKit
import Foundation
import UIKit
import PDFKit

/// A saved local cover URL is absolute, and the app's container moves on reinstall and on a
/// restore from backup (#295). `relocated` re-roots anything under a `LocalLibrary` directory
/// onto the current one; decoders apply it, so data already saved repairs itself on load.
enum LocalLibraryPaths {
    static let defaultRoot = WorkStore.applicationSupportDirectory().appendingPathComponent("LocalLibrary")

    static func relocated(_ url: URL?, root: URL = defaultRoot) -> URL? {
        guard let url, url.isFileURL else { return url }
        let components = url.pathComponents
        guard let localLibraryIndex = components.lastIndex(of: "LocalLibrary"),
              localLibraryIndex + 1 < components.count else { return url }
        return components[(localLibraryIndex + 1)...].reduce(root) { $0.appendingPathComponent($1) }
    }
}

enum LocalImportResult: Equatable {
    case imported(LocalItemRecord)
    case duplicate(itemId: String)
}

struct LocalImportProgress: Sendable, Equatable {
    let fileName: String
    let completed: Int
    let total: Int
}

enum LocalImportError: Error, Equatable {
    case noImages
    case unreadableArchive(ZipArchiveError)
    case unreadablePDF
    case passwordProtectedPDF
    case cancelled
    case insufficientSpace
}

private struct PDFImportRequest {
    let source: URL
    let archive: URL
    let item: URL
    let destination: URL
    let staging: URL
    let itemId: String
    let hash: String
    let byteSize: Int
    let title: String
}

actor LocalLibraryStore {
    static let shared = LocalLibraryStore(root: LocalLibraryPaths.defaultRoot)
    let root: URL
    private let fm = FileManager.default

    init(root: URL) {
        self.root = root
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
        let staging = root.appendingPathComponent(".staging")
        try? fm.removeItem(at: staging)
        try? fm.createDirectory(at: staging, withIntermediateDirectories: true)
    }

    nonisolated static func authoritativeChapterIDs(root: URL = LocalLibraryPaths.defaultRoot) -> Set<String> {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return [] }
        let records = urls.filter { $0.lastPathComponent != ".staging" }
            .compactMap { try? Data(contentsOf: $0.appendingPathComponent("item.json")) }
            .compactMap { try? JSONDecoder().decode(LocalItemRecord.self, from: $0) }
        // This static snapshot is only used by synchronous history matching. The same
        // label-building path as chapters(forMangaID:) decides collisions and suffixes.
        let ids = records.flatMap { record -> [(String, String, String)] in
            guard record.chapters.count == 1, let number = record.comicInfo?.number,
                  Double(number) != nil else { return [] }
            let mangaID = LocalSeriesIdentity.normalizedSeries(record.comicInfo?.series)
                .map(LocalSeriesIdentity.seriesID) ?? record.itemId
            return [("\(record.itemId)/\(record.chapters[0].number)", mangaID, number)]
        }
        // The actor's label algorithm is mirrored here only to keep the synchronous
        // snapshot API usable by HistoryStore; no persisted value is changed.
        return Set(ids.compactMap { id, mangaID, number in
            let matching = records.filter {
                (LocalSeriesIdentity.normalizedSeries($0.comicInfo?.series).map(LocalSeriesIdentity.seriesID) ?? $0.itemId) == mangaID
            }
                .sorted(by: Self.seriesRecordBefore)
            var used = Set<String>()
            for (position, item) in matching.enumerated() {
                let base = Self.seriesBase(item, position: position + 1)
                for chapter in item.chapters {
                    let candidate = item.chapters.count == 1 ? base : "\(base).\(chapter.number)"
                    var label = candidate
                    var suffix = 0
                    while used.contains(label) { suffix += 1; label = "\(candidate).\(suffix)" }
                    used.insert(label)
                    if "\(item.itemId)/\(chapter.number)" == id && label == number { return id }
                }
            }
            return nil
        })
    }

    /// Copies the source under a coordinated read. A file opened in place from iCloud Drive can
    /// be a placeholder until then; the coordinated read is what downloads it (#294).
    private func coordinatedCopy(from source: URL, to destination: URL) throws {
        var coordinationError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: [],
                                       error: &coordinationError) { readable in
            do { try fm.copyItem(at: readable, to: destination) } catch { copyError = error }
        }
        if let error = coordinationError ?? copyError { throw error }
    }

    func importArchive(at source: URL) async throws -> LocalImportResult {
        try await importArchive(at: source, progress: nil)
    }

    func importArchive(at source: URL, progress: (@Sendable (LocalImportProgress) -> Void)?) async throws -> LocalImportResult {
        let staging = root.appendingPathComponent(".staging").appendingPathComponent(UUID().uuidString)
        let archive = staging.appendingPathComponent("archive")
        let item = staging.appendingPathComponent("item")
        do {
            try Task.checkCancellation()
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            try coordinatedCopy(from: source, to: archive)
            try Task.checkCancellation()
            let bytes = try Data(contentsOf: archive, options: .mappedIfSafe)
            try Task.checkCancellation()
            let digest = SHA256.hash(data: bytes)
            let hash = digest.map { String(format: "%02x", $0) }.joined()
            let itemId = String(hash.prefix(32))
            let destination = root.appendingPathComponent(itemId)
            if fm.fileExists(atPath: destination.appendingPathComponent("item.json").path) {
                try? fm.removeItem(at: staging)
                return .duplicate(itemId: itemId)
            }
            let filenameTitle = Self.filenameTitle(for: source)
            let isPDF = bytes.starts(with: Data("%PDF-".utf8))
                || source.pathExtension.caseInsensitiveCompare("pdf") == .orderedSame
            if isPDF {
                let request = PDFImportRequest(source: source, archive: archive, item: item, destination: destination,
                                               staging: staging, itemId: itemId, hash: hash, byteSize: bytes.count,
                                               title: filenameTitle)
                return try await importPDF(request, progress: progress)
            }
            let reader = try openArchive(at: archive)
            let archiveChapters = try reader.chapters()
            guard !archiveChapters.isEmpty else { throw LocalImportError.noImages }
            let comicInfo = try readComicInfo(from: reader)
            let title = comicInfo?.series ?? comicInfo?.title ?? filenameTitle
            let groups = chapterGroups(from: archiveChapters, title: title)
            try fm.createDirectory(at: item, withIntermediateDirectories: true)
            var storedChapters: [LocalChapter] = []
            for (chapterIndex, group) in groups.enumerated() {
                try Task.checkCancellation()
                let pageDir = item.appendingPathComponent("pages/\(chapterIndex + 1)")
                try fm.createDirectory(at: pageDir, withIntermediateDirectories: true)
                var files: [String] = []
                for (pageIndex, entry) in group.1.enumerated() {
                    try Task.checkCancellation()
                    let ext = URL(fileURLWithPath: entry.name).pathExtension.lowercased()
                    let file = String(format: "%04d.%@", pageIndex + 1, ext)
                    let page = try reader.data(for: entry)
                    try Task.checkCancellation()
                    try page.write(to: pageDir.appendingPathComponent(file), options: .atomic)
                    files.append(file)
                    progress?(LocalImportProgress(fileName: source.lastPathComponent,
                                                  completed: pageIndex + 1,
                                                  total: group.1.count))
                    try Task.checkCancellation()
                }
                let chapterTitle = Self.chapterLabel(for: comicInfo, fallback: group.0 == "Root" ? title : group.0,
                                                     isSingleChapter: groups.count == 1)
                storedChapters.append(LocalChapter(number: chapterIndex + 1,
                    title: chapterTitle,
                    pageCount: files.count, pageFiles: files))
            }
            var pageURLs: [URL] = []
            for chapter in storedChapters {
                try Task.checkCancellation()
                for pageFile in chapter.pageFiles {
                    try Task.checkCancellation()
                    let pageURL = item.appendingPathComponent("pages/\(chapter.number)").appendingPathComponent(pageFile)
                    pageURLs.append(pageURL)
                }
            }
            if let cover = Self.coverPage(pageURLs: pageURLs, frontCoverPageIndex: comicInfo?.frontCoverPageIndex,
                                          isDecodable: { UIImage(contentsOfFile: $0.path) != nil }) {
                try writeCover(from: cover, to: item.appendingPathComponent("cover.jpg"))
            }
            let record = LocalItemRecord(itemId: itemId, title: title, sourceFilename: source.lastPathComponent,
                sha256: hash, byteSize: bytes.count, importedAt: Date(), chapters: storedChapters, comicInfo: comicInfo)
            let encoded = try JSONEncoder().encode(record)
            try encoded.write(to: item.appendingPathComponent("item.json"), options: .atomic)
            try? fm.removeItem(at: archive)
            try Task.checkCancellation()
            try fm.moveItem(at: item, to: destination)
            try? fm.removeItem(at: staging)
            return .imported(record)
        } catch {
            try? fm.removeItem(at: staging)
            if error is CancellationError { throw LocalImportError.cancelled }
            throw error
        }
    }

    static func filenameTitle(for source: URL) -> String {
        source.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ")
    }

    private func readComicInfo(from reader: ZipArchiveReader) throws -> ComicInfo? {
        guard let entry = reader.listEntries().first(where: {
            !$0.isDirectory && !$0.name.contains("/") && $0.name.caseInsensitiveCompare("ComicInfo.xml") == .orderedSame
        }) else { return nil }
        return try? ComicInfo.parse(reader.data(for: entry))
    }

    private func openArchive(at url: URL) throws -> ZipArchiveReader {
        do { return try ZipArchiveReader(url: url) } catch let error as ZipArchiveError {
            throw LocalImportError.unreadableArchive(error)
        }
    }

    private func importPDF(_ request: PDFImportRequest,
                           progress: (@Sendable (LocalImportProgress) -> Void)?) async throws -> LocalImportResult {
        do {
            return try await importVectorPDF(request, progress: progress)
        } catch is CancellationError {
            throw LocalImportError.cancelled
        } catch let error as LocalImportError {
            throw error
        } catch {
            throw isOutOfSpace(error) ? LocalImportError.insufficientSpace : LocalImportError.unreadablePDF
        }
    }

    private func importVectorPDF(_ request: PDFImportRequest,
                                 progress: (@Sendable (LocalImportProgress) -> Void)?) async throws -> LocalImportResult {
        try Task.checkCancellation()
        guard let document = PDFDocument(url: request.archive) else { throw LocalImportError.unreadablePDF }
        if document.isLocked { throw LocalImportError.passwordProtectedPDF }
        guard document.pageCount > 0, let page = document.page(at: 0) else { throw LocalImportError.unreadablePDF }
        progress?(LocalImportProgress(fileName: request.source.lastPathComponent, completed: 1, total: 2))
        try Task.checkCancellation()
        try fm.createDirectory(at: request.item, withIntermediateDirectories: true)
        try writePDFCover(from: page, to: request.item.appendingPathComponent("cover.jpg"))
        try fm.moveItem(at: request.archive, to: request.item.appendingPathComponent("document.pdf"))
        let chapter = LocalChapter(number: 1, title: request.title, pageCount: document.pageCount, documentFilename: "document.pdf")
        let record = LocalItemRecord(itemId: request.itemId, title: request.title, sourceFilename: request.source.lastPathComponent,
                                     sha256: request.hash, byteSize: request.byteSize, importedAt: Date(), chapters: [chapter])
        try JSONEncoder().encode(record).write(to: request.item.appendingPathComponent("item.json"), options: .atomic)
        progress?(LocalImportProgress(fileName: request.source.lastPathComponent, completed: 2, total: 2))
        try Task.checkCancellation()
        if fm.fileExists(atPath: request.destination.appendingPathComponent("item.json").path) {
            try? fm.removeItem(at: request.staging)
            return .duplicate(itemId: request.itemId)
        }
        try fm.moveItem(at: request.item, to: request.destination)
        try? fm.removeItem(at: request.staging)
        return .imported(record)
    }

    /// The only page a vector import renders: page one, at most 512 px on its long edge, for the
    /// Library card. A quarter-turned page swaps its crop box's sides, as the reader will.
    private func writePDFCover(from page: PDFPage, to destination: URL) throws {
        let box = page.bounds(for: .cropBox)
        let isQuarterTurn = page.rotation % 180 != 0
        let width = isQuarterTurn ? box.height : box.width
        let height = isQuarterTurn ? box.width : box.height
        guard width > 0, height > 0 else { throw LocalImportError.unreadablePDF }
        let scale = 512 / max(width, height)
        let size = CGSize(width: max(1, floor(width * scale)), height: max(1, floor(height * scale)))
        let thumbnail = page.thumbnail(of: size, for: .cropBox)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let cover = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            thumbnail.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let data = cover.jpegData(compressionQuality: 0.9) else { throw LocalImportError.unreadablePDF }
        try data.write(to: destination, options: .atomic)
    }

    func record(itemId: String) -> LocalItemRecord? {
        let url = root.appendingPathComponent(itemId).appendingPathComponent("item.json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(LocalItemRecord.self, from: data)
    }

    func isLegacyRasterPDF(itemId: String) -> Bool {
        guard let record = record(itemId: itemId),
              URL(fileURLWithPath: record.sourceFilename).pathExtension.caseInsensitiveCompare("pdf") == .orderedSame
        else { return false }
        return record.chapters.allSatisfy { chapter in
            if case .images = chapter.pageStorage { return true }
            return false
        }
    }

    func allRecords() -> [LocalItemRecord] {
        guard let urls = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return [] }
        return urls.filter { $0.lastPathComponent != ".staging" }
            .compactMap { try? Data(contentsOf: $0.appendingPathComponent("item.json")) }
            .compactMap { try? JSONDecoder().decode(LocalItemRecord.self, from: $0) }
    }

    func records(forMangaID id: String) -> [LocalItemRecord] {
        guard id.hasPrefix("series-") else { return record(itemId: id).map { [$0] } ?? [] }
        return allRecords().filter { record in
            guard let series = LocalSeriesIdentity.normalizedSeries(record.comicInfo?.series) else { return false }
            return LocalSeriesIdentity.seriesID(for: series) == id
        }
    }

    // The returned provenance travels beside the label to avoid a second derivation.
    // swiftlint:disable:next large_tuple
    func chapters(forMangaID id: String) -> [(record: LocalItemRecord, chapter: LocalChapter, number: String, authoritative: Bool)] {
        let records = records(forMangaID: id)
        guard id.hasPrefix("series-") else {
            return records.flatMap { record in record.chapters.map { chapter in
                let number = "\(chapter.number)"
                let authoritative = record.chapters.count == 1 &&
                    Double(record.comicInfo?.number ?? "") != nil && number == record.comicInfo?.number
                return (record, chapter, number, authoritative)
            } }
        }
        let ordered = records.sorted { Self.seriesRecordBefore($0, $1) }
        var used = Set<String>()
        // swiftlint:disable:next large_tuple
        var result: [(record: LocalItemRecord, chapter: LocalChapter, number: String, authoritative: Bool)] = []
        for (position, record) in ordered.enumerated() {
            let base = Self.seriesBase(record, position: position + 1)
            for chapter in record.chapters {
                let candidate = record.chapters.count == 1 ? base : "\(base).\(chapter.number)"
                var number = candidate
                var suffix = 0
                while used.contains(number) {
                    suffix += 1
                    number = "\(candidate).\(suffix)"
                }
                used.insert(number)
                let authoritative = record.chapters.count == 1 &&
                    Double(record.comicInfo?.number ?? "") != nil && number == record.comicInfo?.number
                result.append((record, chapter, number, authoritative))
            }
        }
        return result
    }

    func hasAuthoritativeChapterNumber(chapterId: String) -> Bool {
        let parts = chapterId.split(separator: "/")
        guard parts.count == 2, let chapterNumber = Int(parts[1]),
              let record = record(itemId: String(parts[0])), record.chapters.count == 1,
              record.chapters[0].number == chapterNumber,
              let comicNumber = record.comicInfo?.number, Double(comicNumber) != nil else { return false }
        let mangaID = LocalSeriesIdentity.normalizedSeries(record.comicInfo?.series)
            .map(LocalSeriesIdentity.seriesID) ?? record.itemId
        return chapters(forMangaID: mangaID).contains {
            $0.record.itemId == record.itemId && $0.chapter.number == chapterNumber && $0.number == comicNumber && $0.authoritative
        }
    }

    func seriesMetadata(for id: String) -> LocalItemRecord? {
        records(forMangaID: id).sorted { Self.seriesRecordBefore($0, $1) }.first
    }

    nonisolated static func seriesRecordBefore(_ lhs: LocalItemRecord, _ rhs: LocalItemRecord) -> Bool {
        let lv = Double(lhs.comicInfo?.volume ?? "") ?? .infinity
        let rv = Double(rhs.comicInfo?.volume ?? "") ?? .infinity
        if lv != rv { return lv < rv }
        let ln = Double(lhs.comicInfo?.number ?? "") ?? .infinity
        let rn = Double(rhs.comicInfo?.number ?? "") ?? .infinity
        if ln != rn { return ln < rn }
        return lhs.sourceFilename.localizedStandardCompare(rhs.sourceFilename) == .orderedAscending
    }

    nonisolated private static func seriesBase(_ record: LocalItemRecord, position: Int) -> String {
        if let number = record.comicInfo?.number, Double(number) != nil { return number }
        if let volume = record.comicInfo?.volume, Double(volume) != nil { return volume }
        if let match = record.sourceFilename.range(of: "\\d+", options: .regularExpression) {
            return String(record.sourceFilename[match])
        }
        return "\(position)"
    }

    func pageURLs(itemId: String, chapter: Int) -> [URL] {
        guard let record = record(itemId: itemId),
              let chapterRecord = record.chapters.first(where: { $0.number == chapter }) else { return [] }
        guard case .images(let files) = chapterRecord.pageStorage else { return [] }
        return files.map { root.appendingPathComponent(itemId).appendingPathComponent("pages/\(chapter)/\($0)") }
    }

    func pageReferences(itemId: String, chapter: Int) -> [ReaderPage] {
        guard let record = record(itemId: itemId),
              let chapterRecord = record.chapters.first(where: { $0.number == chapter }) else { return [] }
        switch chapterRecord.pageStorage {
        case .images:
            return pageURLs(itemId: itemId, chapter: chapter).map(ReaderPage.image)
        case .pdf(let documentFilename):
            let documentURL = root.appendingPathComponent(itemId).appendingPathComponent(documentFilename)
            return (0..<chapterRecord.pageCount).map { .pdf(documentURL: documentURL, pageIndex: $0) }
        }
    }

    func coverURL(itemId: String) -> URL? {
        let url = root.appendingPathComponent(itemId).appendingPathComponent("cover.jpg")
        return fm.fileExists(atPath: url.path) ? url : nil
    }

    func itemSize(itemId: String) -> Int {
        let item = root.appendingPathComponent(itemId)
        return (fm.enumerator(at: item, includingPropertiesForKeys: [.fileSizeKey])?.compactMap { value in
            guard let url = value as? URL else { return nil }
            return try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        }.reduce(0, +)) ?? 0
    }

    func usage() -> (count: Int, bytes: Int) {
        let records = allRecords()
        return (records.count, records.reduce(0) { $0 + itemSize(itemId: $1.itemId) })
    }

    func delete(itemId: String) throws {
        if itemId.hasPrefix("series-") {
            for record in records(forMangaID: itemId) {
                try fm.removeItem(at: root.appendingPathComponent(record.itemId))
            }
        } else {
            try fm.removeItem(at: root.appendingPathComponent(itemId))
        }
    }

    private func writeCover(from source: URL, to destination: URL) throws {
        guard let image = UIImage(contentsOfFile: source.path), let cgImage = image.cgImage else {
            throw LocalImportError.noImages
        }
        let scale = min(1, 512 / max(CGFloat(cgImage.width), CGFloat(cgImage.height)))
        let size = CGSize(width: max(1, floor(CGFloat(cgImage.width) * scale)),
                          height: max(1, floor(CGFloat(cgImage.height) * scale)))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let thumbnail = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        guard let data = thumbnail.jpegData(compressionQuality: 0.9) else { throw LocalImportError.noImages }
        try data.write(to: destination, options: .atomic)
    }

    private func isOutOfSpace(_ error: Error) -> Bool {
        let nsError = error as NSError
        return nsError.domain == NSCocoaErrorDomain && nsError.code == NSFileWriteOutOfSpaceError
    }

    private func chapterGroups(from chapters: [ZipArchiveReader.Chapter], title: String) -> [(String, [ZipArchiveReader.Entry])] {
        let sorted = chapters.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        let root = sorted.first(where: { $0.name == "Root" })
        let folders = sorted.filter { $0.name != "Root" }
        guard folders.count > 1 else {
            guard let folder = folders.first else { return [(title, root?.pages ?? [])] }
            return root.map { [("Root", $0.pages), (folder.name, folder.pages)] } ?? [(title, folder.pages)]
        }
        return (root.map { [("Root", $0.pages)] } ?? []) + folders.map { ($0.name, $0.pages) }
    }

    static func chapterLabel(for comicInfo: ComicInfo?, fallback: String, isSingleChapter: Bool = true) -> String {
        guard isSingleChapter else { return fallback }
        if let volume = comicInfo?.volume, let number = comicInfo?.number { return "Vol. \(volume) · Ch. \(number)" }
        if let number = comicInfo?.number { return "Ch. \(number)" }
        if let volume = comicInfo?.volume { return "Vol. \(volume)" }
        return comicInfo?.title ?? fallback
    }

    static func coverPage(pageURLs: [URL], frontCoverPageIndex: Int?, isDecodable: (URL) -> Bool) -> URL? {
        if let index = frontCoverPageIndex, pageURLs.indices.contains(index), isDecodable(pageURLs[index]) {
            return pageURLs[index]
        }
        for pageURL in pageURLs where isDecodable(pageURL) { return pageURL }
        return nil
    }
}
