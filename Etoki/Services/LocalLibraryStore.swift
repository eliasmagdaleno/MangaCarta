import CryptoKit
import Foundation
import UIKit
import PDFKit
import ImageIO
import UniformTypeIdentifiers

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

/// Import-only information never belongs in the persisted item record.
struct LocalImportOutcome {
    let result: LocalImportResult
    var skippedPageCount = 0
}

struct LocalImportRules {
    let isStrict: Bool
    static func rules(for format: LocalItemFormat) -> LocalImportRules {
        LocalImportRules(isStrict: format == .rar || format == .epub)
    }
}

struct LocalEmbeddedMetadata {
    let comicInfo: ComicInfo
    let cover: LocalArchiveEntry?

    init(package: EPUBPackage) {
        let metadata = package.metadata
        let manga: String?
        switch metadata.readingMode {
        case .rightToLeft: manga = "YesAndRightToLeft"
        case .leftToRight: manga = "No"
        default: manga = nil
        }
        comicInfo = ComicInfo(series: metadata.series, title: metadata.title, number: nil,
                              volume: metadata.seriesPosition, summary: metadata.summary,
                              writer: metadata.creators.isEmpty ? nil : metadata.creators.joined(separator: ", "),
                              genres: [], frontCoverPageIndex: nil, manga: manga)
        cover = package.cover
    }

    func merging(_ root: ComicInfo?) -> ComicInfo {
        ComicInfo(series: root?.series ?? comicInfo.series, title: root?.title ?? comicInfo.title,
                  number: root?.number, volume: root?.volume ?? comicInfo.volume,
                  summary: root?.summary ?? comicInfo.summary, writer: root?.writer ?? comicInfo.writer,
                  genres: root?.genres ?? [], frontCoverPageIndex: root?.frontCoverPageIndex,
                  manga: root?.readingMode != nil ? root?.manga : comicInfo.manga)
    }
}

struct LocalImportProgress: Sendable, Equatable {
    let fileName: String
    let completed: Int
    let total: Int
    let format: LocalItemFormat?

    init(fileName: String, completed: Int, total: Int, format: LocalItemFormat? = nil) {
        self.fileName = fileName; self.completed = completed; self.total = total; self.format = format
    }
}

enum LocalImportError: Error, Equatable {
    case noImages
    case unreadableArchive(ZipArchiveError)
    case unreadablePDF
    case passwordProtectedPDF
    case cancelled
    case insufficientSpace
    case passwordProtectedArchive
    case multiVolumeArchive
    case unreadableRAR(RARArchiveError)
    case protectedEPUB
    case reflowableEPUB
    case externalEPUBPages
    case oversizedEPUB
    case unreadableEPUB
}

/// Bytes kept free beyond the remaining declared RAR output, checked before every extraction.
let localImportStagingReserve: UInt64 = 32 * 1024 * 1024

enum LocalArchiveFormatSniffer {
    static let rar4Magic: [UInt8] = [0x52, 0x61, 0x72, 0x21, 0x1a, 0x07, 0x00]
    static let rar5Magic: [UInt8] = [0x52, 0x61, 0x72, 0x21, 0x1a, 0x07, 0x01, 0x00]

    static func isRAR(bytes: Data, source: URL) -> Bool {
        if bytes.starts(with: rar4Magic) || bytes.starts(with: rar5Magic) { return true }
        let ext = source.pathExtension.lowercased()
        return (ext == "cbr" || ext == "rar") && !bytes.starts(with: [0x50, 0x4b])
    }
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

private struct LocalChapterProvenance: Sendable {
    let record: LocalItemRecord
    let chapter: LocalChapter
    let number: String
    let authoritative: Bool
}

/// A synchronous, in-memory view of authoritative local chapter ids for HistoryStore's
/// main-actor read paths. LocalLibraryStore is the sole writer.
final class LocalChapterNumberSnapshot: @unchecked Sendable {
    private let lock = NSLock()
    private var ids = Set<String>()

    func contains(_ chapterID: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return ids.contains(chapterID)
    }

    func replace(with ids: Set<String>) {
        lock.lock()
        defer { lock.unlock() }
        self.ids = ids
    }
}

actor LocalLibraryStore {
    static let shared = LocalLibraryStore(root: LocalLibraryPaths.defaultRoot)
    let root: URL
    nonisolated let authoritativeChapterSnapshot = LocalChapterNumberSnapshot()
    private let fm = FileManager.default
    private let availableCapacity: @Sendable (URL) throws -> UInt64
    private let rarReader: @Sendable (URL) throws -> any LocalArchiveReading
    private let rarGate: RARDecodeGate
    private let importGate: LocalImportGate
    private let copyItem: @Sendable (URL, URL) throws -> Void
    private let pageYield: @Sendable () async -> Void
    nonisolated let catalogRevision = LocalCatalogRevision()

    /// `rarDriver` and `rarReader` are test seams: the default reads RAR through Cunrar, and
    /// `rarReader`, when given, replaces the whole reader (it wins over `rarDriver`).
    init(root: URL,
         availableCapacity: @escaping @Sendable (URL) throws -> UInt64 = LocalLibraryStore.filesystemCapacity,
         rarDriver: RARArchiveDriver = CunrarArchiveDriver(),
         rarReader: (@Sendable (URL) throws -> any LocalArchiveReading)? = nil,
         rarGate: RARDecodeGate = .shared,
         importGate: LocalImportGate = LocalImportGate(),
         copyItem: @escaping @Sendable (URL, URL) throws -> Void = { try FileManager.default.copyItem(at: $0, to: $1) },
         pageYield: @escaping @Sendable () async -> Void = { await Task.yield() }) {
        self.root = root
        self.availableCapacity = availableCapacity
        self.rarReader = rarReader ?? { try RARArchiveReader(url: $0, driver: rarDriver) }
        self.rarGate = rarGate
        self.importGate = importGate
        self.copyItem = copyItem
        self.pageYield = pageYield
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
        let staging = root.appendingPathComponent(".staging")
        try? fm.removeItem(at: staging)
        try? fm.createDirectory(at: staging, withIntermediateDirectories: true)
        authoritativeChapterSnapshot.replace(with: Self.authoritativeChapterIDs(at: root))
    }

    func refreshAuthoritativeChapterSnapshot() {
        authoritativeChapterSnapshot.replace(with: Self.authoritativeChapterIDs(at: root))
        catalogRevision.advance()
    }

    nonisolated private static func authoritativeChapterIDs(at root: URL) -> Set<String> {
        let recordsByMangaID = Dictionary(grouping: records(at: root)) { record in
            LocalSeriesIdentity.normalizedSeries(record.comicInfo?.series)
                .map(LocalSeriesIdentity.seriesID) ?? record.itemId
        }
        let ids = recordsByMangaID.reduce(into: Set<String>()) { result, pair in
            result.formUnion(chapters(forMangaID: pair.key, records: pair.value).compactMap { item in
                guard item.authoritative else { return nil }
                return "\(item.record.itemId)/\(item.chapter.number)"
            })
        }
        return ids
    }

    nonisolated private static func records(at root: URL) -> [LocalItemRecord] {
        guard let urls = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else {
            return []
        }
        return urls.filter { $0.lastPathComponent != ".staging" }
            .compactMap { try? Data(contentsOf: $0.appendingPathComponent("item.json")) }
            .compactMap { try? JSONDecoder().decode(LocalItemRecord.self, from: $0) }
    }

    /// Copies the source under a coordinated read. A file opened in place from iCloud Drive can
    /// be a placeholder until then; the coordinated read is what downloads it (#294).
    private func coordinatedCopy(from source: URL, to destination: URL) throws {
        var coordinationError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: [],
                                       error: &coordinationError) { readable in
            do { try copyItem(readable, destination) } catch { copyError = error }
        }
        if let error = coordinationError ?? copyError { throw error }
    }

    func importArchive(at source: URL) async throws -> LocalImportResult {
        try await importArchive(at: source, progress: nil)
    }

    func importArchive(at source: URL, progress: (@Sendable (LocalImportProgress) -> Void)?) async throws -> LocalImportResult {
        try await importArchiveOutcome(at: source, progress: progress).result
    }

    func importArchiveOutcome(at source: URL,
                              progress: (@Sendable (LocalImportProgress) -> Void)? = nil) async throws -> LocalImportOutcome {
        do { try await importGate.acquire() }
        catch is CancellationError { throw LocalImportError.cancelled }
        do {
            let result = try await importExclusively(at: source, progress: progress)
            await importGate.release()
            return result
        } catch {
            await importGate.release()
            throw error
        }
    }

    private func importExclusively(at source: URL,
                                   progress: (@Sendable (LocalImportProgress) -> Void)?) async throws -> LocalImportOutcome {
        let staging = root.appendingPathComponent(".staging").appendingPathComponent(UUID().uuidString)
        let archive = staging.appendingPathComponent("archive")
        let item = staging.appendingPathComponent("item")
        do {
            try Task.checkCancellation()
            guard try source.resourceValues(forKeys: [.isDirectoryKey]).isDirectory != true else {
                throw LocalImportError.unreadableEPUB
            }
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
                return LocalImportOutcome(result: .duplicate(itemId: itemId))
            }
            let filenameTitle = Self.filenameTitle(for: source)
            let isPDF = bytes.starts(with: Data("%PDF-".utf8))
                || source.pathExtension.caseInsensitiveCompare("pdf") == .orderedSame
            if isPDF {
                let request = PDFImportRequest(source: source, archive: archive, item: item, destination: destination,
                                               staging: staging, itemId: itemId, hash: hash, byteSize: bytes.count,
                                               title: filenameTitle)
                return LocalImportOutcome(result: try await importPDF(request, progress: progress))
            }
            if LocalArchiveFormatSniffer.isRAR(bytes: bytes, source: source) {
                let gate = rarGate
                await gate.acquire()
                do {
                    try Task.checkCancellation()
                    let result = try await importImages(reader: try openRAR(at: archive), format: .rar, source: source,
                                                  archive: archive, item: item, destination: destination, staging: staging, itemId: itemId,
                                                  hash: hash, byteSize: bytes.count, filenameTitle: filenameTitle,
                                                  progress: progress)
                    await gate.release()
                    return LocalImportOutcome(result: result)
                } catch {
                    await gate.release()
                    throw error
                }
            }
            let zip = try mapReader { try ZipArchiveReader(url: archive) }
            if EPUBArchiveReader.recognizes(zip, source: source) {
                let reader = try mapReader { try EPUBArchiveReader(zip: zip) }
                let result = try await importImages(reader: reader, format: .epub, source: source,
                    archive: archive, item: item, destination: destination, staging: staging, itemId: itemId,
                    hash: hash, byteSize: bytes.count, filenameTitle: filenameTitle,
                    embedded: LocalEmbeddedMetadata(package: reader.package), progress: progress)
                return LocalImportOutcome(result: result, skippedPageCount: reader.package.skippedPageCount)
            }
            return LocalImportOutcome(result: try await importImages(reader: ZIPLocalArchiveReader(reader: zip), format: .zip, source: source,
                                    archive: archive, item: item, destination: destination, staging: staging, itemId: itemId,
                                    hash: hash, byteSize: bytes.count, filenameTitle: filenameTitle,
                                    progress: progress))
        } catch {
            try? fm.removeItem(at: staging)
            if error is CancellationError { throw LocalImportError.cancelled }
            if isOutOfSpace(error) { throw LocalImportError.insufficientSpace }
            throw error
        }
    }

    // swiftlint:disable:next function_parameter_count
    private func importImages(reader: any LocalArchiveReading, format: LocalItemFormat, source: URL, archive: URL,
                              item: URL, destination: URL, staging: URL, itemId: String, hash: String, byteSize: Int,
                              filenameTitle: String,
                              embedded: LocalEmbeddedMetadata? = nil,
                              progress: (@Sendable (LocalImportProgress) -> Void)?) async throws -> LocalImportResult {
            let rules = LocalImportRules.rules(for: format)
            if format == .rar {
                let listedBytes = try mapReader { try reader.entries().reduce(UInt64(0)) { $0 + $1.uncompressedSize } }
                try ensureCapacity(for: listedBytes)
            }
            let archiveChapters = try mapReader { try reader.chapters() }
            var remaining = rules.isStrict ? archiveChapters.flatMap(\.pages).reduce(UInt64(0)) { $0 + $1.uncompressedSize } : 0
            if rules.isStrict { try ensureCapacity(for: remaining) }
            guard !archiveChapters.isEmpty else { throw LocalImportError.noImages }
            let rootInfo = try readComicInfo(from: reader, strict: rules.isStrict)
            let comicInfo = embedded.map { $0.merging(rootInfo) } ?? rootInfo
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
                    if rules.isStrict { try ensureCapacity(for: remaining) }
                    let file = try autoreleasepool {
                        let page = try mapReader { try reader.data(for: entry) }
                        try Task.checkCancellation()
                        if rules.isStrict {
                            guard ImageCache.withinPixelLimit(page), UIImage(data: page) != nil else {
                                throw format == .epub ? LocalImportError.unreadableEPUB : LocalImportError.unreadableRAR(.corrupt)
                            }
                        }
                        let ext = format == .epub ? Self.imageExtension(page) : URL(fileURLWithPath: entry.path).pathExtension.lowercased()
                        let file = String(format: "%04d.%@", pageIndex + 1, ext)
                        try page.write(to: pageDir.appendingPathComponent(file), options: .atomic)
                        return file
                    }
                    remaining -= min(remaining, entry.uncompressedSize)
                    files.append(file)
                    progress?(LocalImportProgress(fileName: source.lastPathComponent,
                                                  completed: pageIndex + 1,
                                                  total: group.1.count, format: format == .zip ? nil : format))
                    await pageYield()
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
            if format == .epub {
                try writeEPUBCover(reader: reader, pages: pageURLs, info: comicInfo, embedded: embedded,
                                   destination: item.appendingPathComponent("cover.jpg"))
            } else if let cover = Self.coverPage(pageURLs: pageURLs, frontCoverPageIndex: comicInfo?.frontCoverPageIndex,
                                          isDecodable: { UIImage(contentsOfFile: $0.path) != nil }) {
                try writeCover(from: cover, to: item.appendingPathComponent("cover.jpg"))
            }
            let record = LocalItemRecord(itemId: itemId, title: title, sourceFilename: source.lastPathComponent,
                sha256: hash, byteSize: byteSize, importedAt: Date(), chapters: storedChapters, comicInfo: comicInfo,
                format: format)
            let encoded = try JSONEncoder().encode(record)
            try encoded.write(to: item.appendingPathComponent("item.json"), options: .atomic)
            try? fm.removeItem(at: archive)
            try Task.checkCancellation()
            if fm.fileExists(atPath: destination.appendingPathComponent("item.json").path) {
                try? fm.removeItem(at: staging)
                return .duplicate(itemId: itemId)
            }
            try fm.moveItem(at: item, to: destination)
            try? fm.removeItem(at: staging)
            refreshAuthoritativeChapterSnapshot()
            return .imported(record)
    }

    static func filenameTitle(for source: URL) -> String {
        source.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ")
    }

    /// Nested or malformed ComicInfo is ignored. For RAR (`strict`) a decode failure is not:
    /// cancellation, budget, corruption and storage errors still propagate.
    private func readComicInfo(from reader: any LocalArchiveReading, strict: Bool) throws -> ComicInfo? {
        guard let entry = try mapReader({ try reader.entries() }).first(where: {
            !$0.isDirectory && !$0.path.contains("/") && $0.path.caseInsensitiveCompare("ComicInfo.xml") == .orderedSame
        }) else { return nil }
        if strict {
            try ensureCapacity(for: entry.uncompressedSize)
            let data = try mapReader { try reader.data(for: entry) }
            return ComicInfo.parse(data)
        }
        return try? ComicInfo.parse(reader.data(for: entry))
    }

    private func openRAR(at url: URL) throws -> any LocalArchiveReading {
        try mapReader { try rarReader(url) }
    }

    /// Maps reader errors to the importer's errors; cancellation stays distinct.
    private func mapReader<T>(_ body: () throws -> T) throws -> T {
        do { return try body() } catch let error as RARArchiveError {
            switch error {
            case .cancelled: throw CancellationError()
            case .passwordProtected: throw LocalImportError.passwordProtectedArchive
            case .multiVolume: throw LocalImportError.multiVolumeArchive
            default: throw LocalImportError.unreadableRAR(error)
            }
        } catch let error as ZipArchiveError {
            throw LocalImportError.unreadableArchive(error)
        } catch let error as EPUBError {
            switch error {
            case .protected: throw LocalImportError.protectedEPUB
            case .notFixedLayout: throw LocalImportError.reflowableEPUB
            case .externalPages: throw LocalImportError.externalEPUBPages
            case .tooLarge: throw LocalImportError.oversizedEPUB
            case .malformed: throw LocalImportError.unreadableEPUB
            }
        }
    }

    private static func imageExtension(_ data: Data) -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) else { return "img" }
        return UTType(type as String)?.preferredFilenameExtension ?? "img"
    }

    private func writeEPUBCover(reader: any LocalArchiveReading, pages: [URL], info: ComicInfo?,
                                embedded: LocalEmbeddedMetadata?, destination: URL) throws {
        var candidates: [Data] = []
        if let index = info?.frontCoverPageIndex, pages.indices.contains(index),
           let data = try? Data(contentsOf: pages[index]) { candidates.append(data) }
        if let entry = embedded?.cover, let data = try? reader.data(for: entry) { candidates.append(data) }
        // Pages already passed the strict decode check; only one decoded picture is retained.
        for data in candidates where ImageCache.withinPixelLimit(data) && UIImage(data: data) != nil {
            let temporary = destination.deletingLastPathComponent().appendingPathComponent("cover-input")
            try data.write(to: temporary)
            defer { try? fm.removeItem(at: temporary) }
            try writeCover(from: temporary, to: destination)
            return
        }
        if let page = pages.first { try writeCover(from: page, to: destination) }
    }

    /// The copied archive and extracted pages coexist in staging.
    func hasRoom(for bytes: Int64) -> Bool {
        guard bytes >= 0 else { return false }
        let (doubled, overflow) = UInt64(bytes).multipliedReportingOverflow(by: 2)
        guard !overflow else { return false }
        do { try ensureCapacity(for: doubled); return true } catch { return false }
    }

    /// Free space must cover the remaining declared output plus the staging reserve.
    /// Unknown capacity is a recoverable failure, never treated as unlimited.
    private func ensureCapacity(for remaining: UInt64) throws {
        let available: UInt64
        do { available = try availableCapacity(root) } catch { throw LocalImportError.insufficientSpace }
        let (needed, overflow) = remaining.addingReportingOverflow(localImportStagingReserve)
        guard !overflow, available >= needed else { throw LocalImportError.insufficientSpace }
    }

    static let filesystemCapacity: @Sendable (URL) throws -> UInt64 = { url in
        let values = try url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let capacity = values.volumeAvailableCapacityForImportantUsage, capacity >= 0 else {
            throw CocoaError(.fileReadUnknown)
        }
        return UInt64(capacity)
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
                                     sha256: request.hash, byteSize: request.byteSize, importedAt: Date(), chapters: [chapter],
                                     format: .pdf)
        try JSONEncoder().encode(record).write(to: request.item.appendingPathComponent("item.json"), options: .atomic)
        progress?(LocalImportProgress(fileName: request.source.lastPathComponent, completed: 2, total: 2))
        try Task.checkCancellation()
        if fm.fileExists(atPath: request.destination.appendingPathComponent("item.json").path) {
            try? fm.removeItem(at: request.staging)
            return .duplicate(itemId: request.itemId)
        }
        try fm.moveItem(at: request.item, to: request.destination)
        try? fm.removeItem(at: request.staging)
        refreshAuthoritativeChapterSnapshot()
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

    /// Whether `itemId` names a folder directly inside this library. Ids also arrive from saved
    /// and restored data, and `..` or an empty id would name the app's whole data folder.
    nonisolated static func isItemID(_ itemId: String) -> Bool {
        !itemId.isEmpty && !itemId.hasPrefix(".") && !itemId.contains("/") && !itemId.contains("\0")
    }

    func record(itemId: String) -> LocalItemRecord? {
        guard Self.isItemID(itemId) else { return nil }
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
        Self.records(at: root)
    }

    func records(forMangaID id: String) -> [LocalItemRecord] {
        guard id.hasPrefix("series-") else { return record(itemId: id).map { [$0] } ?? [] }
        return allRecords().filter { record in
            guard let series = LocalSeriesIdentity.normalizedSeries(record.comicInfo?.series) else { return false }
            return LocalSeriesIdentity.seriesID(for: series) == id
        }
    }

    /// Every import, grouped by the title it belongs to, from one read of the disk.
    func recordsByMangaID() -> [String: [LocalItemRecord]] {
        Dictionary(grouping: allRecords(), by: LocalImportRegistrar.mangaID)
    }

    // The returned provenance travels beside the label to avoid a second derivation.
    // swiftlint:disable:next large_tuple
    func chapters(forMangaID id: String) -> [(record: LocalItemRecord, chapter: LocalChapter, number: String, authoritative: Bool)] {
        Self.chapters(forMangaID: id, records: records(forMangaID: id)).map {
            ($0.record, $0.chapter, $0.number, $0.authoritative)
        }
    }

    // The snapshot passes its one disk read through the same label and provenance derivation.
    nonisolated private static func chapters(forMangaID id: String, records: [LocalItemRecord])
    -> [LocalChapterProvenance] {
        guard id.hasPrefix("series-") else {
            return records.flatMap { record in record.chapters.map { chapter in
                let number = "\(chapter.number)"
                let authoritative = isAuthoritative(record: record, displayedNumber: number)
                return LocalChapterProvenance(record: record, chapter: chapter,
                                              number: number, authoritative: authoritative)
            } }
        }
        let ordered = records.sorted { seriesRecordBefore($0, $1) }
        var used = Set<String>()
        var result: [LocalChapterProvenance] = []
        for (position, record) in ordered.enumerated() {
            let base = seriesBase(record, position: position + 1)
            for chapter in record.chapters {
                let candidate = record.chapters.count == 1 ? base : "\(base).\(chapter.number)"
                var number = candidate
                var suffix = 0
                while used.contains(number) {
                    suffix += 1
                    number = "\(candidate).\(suffix)"
                }
                used.insert(number)
                let authoritative = isAuthoritative(record: record, displayedNumber: number)
                result.append(LocalChapterProvenance(record: record, chapter: chapter,
                                                     number: number, authoritative: authoritative))
            }
        }
        return result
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

    nonisolated private static func isAuthoritative(record: LocalItemRecord, displayedNumber: String) -> Bool {
        record.chapters.count == 1 &&
            Double(record.comicInfo?.number ?? "") != nil && displayedNumber == record.comicInfo?.number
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
        guard Self.isItemID(itemId) else { return nil }
        let url = root.appendingPathComponent(itemId).appendingPathComponent("cover.jpg")
        return fm.fileExists(atPath: url.path) ? url : nil
    }

    func itemSize(itemId: String) -> Int {
        guard Self.isItemID(itemId) else { return 0 }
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
        guard Self.isItemID(itemId) else { throw CocoaError(.fileNoSuchFile) }
        if itemId.hasPrefix("series-") {
            for record in records(forMangaID: itemId) {
                try fm.removeItem(at: root.appendingPathComponent(record.itemId))
            }
        } else {
            try fm.removeItem(at: root.appendingPathComponent(itemId))
        }
        refreshAuthoritativeChapterSnapshot()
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

    private func chapterGroups(from chapters: [LocalArchiveChapter], title: String) -> [(String, [LocalArchiveEntry])] {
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
