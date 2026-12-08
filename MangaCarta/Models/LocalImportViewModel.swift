import Foundation
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let mangaCartaCBZ = UTType(importedAs: "com.mangacarta.cbz", conformingTo: .zip)
    static let mangaCartaCBR = UTType(importedAs: "com.mangacarta.cbr", conformingTo: .data)
}

extension LocalImportViewModel {
    /// The one list every Files picker uses. The system RAR type is included only when the SDK
    /// knows one; no public identifier is hardcoded.
    static let allowedContentTypes: [UTType] = {
        var types: [UTType] = [.zip, .mangaCartaCBZ, .mangaCartaCBR, .pdf]
        if let rar = UTType(filenameExtension: "rar"), !rar.isDynamic, !types.contains(rar) { types.append(rar) }
        return types
    }()
}

@MainActor
final class LocalImportViewModel: ObservableObject {
    @Published private(set) var isImporting = false
    @Published private(set) var current: LocalImportProgress?
    @Published private(set) var completedFiles = 0
    @Published private(set) var totalFiles = 0
    @Published private(set) var errors: [String] = []

    private var task: Task<Void, Never>?
    private var runID = 0
    private var pendingURLs: [URL] = []
    private var openedURLs: Set<URL> = []
    private var local: LocalLibraryStore = .shared
    private weak var library: LibraryStore?
    private weak var works: WorkStore?
    private weak var readingModes: ReadingModeStore?
    var importFinished: ((Int) -> Void)?

    private let containerRoot: URL

    init(containerRoot: URL = URL(fileURLWithPath: NSHomeDirectory())) {
        self.containerRoot = containerRoot.standardizedFileURL
    }

    func configure(registry: SourceRegistry, library: LibraryStore, works: WorkStore,
                   readingModes: ReadingModeStore) {
        if let source = registry.source(id: LocalSource.sourceID) as? LocalSource {
            local = source.store
        }
        self.library = library
        self.works = works
        self.readingModes = readingModes
    }

    func importFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        pendingURLs.append(contentsOf: urls)
        if isImporting { totalFiles += urls.count; return }
        startImporting()
    }

    private func startImporting() {
        isImporting = true
        current = nil
        errors = []
        completedFiles = 0
        totalFiles = pendingURLs.count
        let local = self.local
        runID += 1
        let runID = self.runID
        task = Task { [weak self] in
            while true {
                guard let self else { break }
                guard !Task.isCancelled, !self.pendingURLs.isEmpty else { break }
                let url = self.pendingURLs.removeFirst()
                let shouldDelete = self.openedURLs.remove(url.standardizedFileURL) != nil
                await self.importOne(url, local: local, shouldDelete: shouldDelete)
            }
            await MainActor.run {
                guard let self, self.runID == runID else { return }
                if self.pendingURLs.isEmpty {
                    self.isImporting = false
                    self.current = nil
                    let imported = max(0, self.completedFiles - self.errors.count)
                    if imported > 0 { self.importFinished?(imported) }
                } else {
                    self.startImporting()
                }
            }
        }
    }

    private func importOne(_ url: URL, local: LocalLibraryStore, shouldDelete: Bool) async {
        let accessing = url.startAccessingSecurityScopedResource()
        do {
            let result = try await local.importArchive(at: url) { [weak self] progress in
                Task { @MainActor [weak self] in self?.current = progress }
            }
            if accessing { url.stopAccessingSecurityScopedResource() }
            if case .imported(let record) = result {
                let series = LocalSeriesIdentity.normalizedSeries(record.comicInfo?.series)
                let mangaID = series.map(LocalSeriesIdentity.seriesID) ?? record.itemId
                let metadata = await local.seriesMetadata(for: mangaID) ?? record
                let numbers = await local.chapters(forMangaID: mangaID).map(\.number)
                let cover = await local.coverURL(itemId: metadata.itemId)
                await MainActor.run {
                    guard let library = self.library else { return }
                    let manga = Manga(id: mangaID, sourceId: LocalSource.sourceID,
                                      title: metadata.comicInfo?.series ?? metadata.title,
                                      description: metadata.comicInfo?.summary ?? "", status: "completed",
                                      year: nil, coverURL: cover, malId: nil)
                    if library.contains(mangaID) {
                        library.updateLocalItem(id: mangaID, title: manga.title, coverURL: cover,
                                               chapterNumbers: numbers)
                    } else {
                        library.toggle(manga)
                        library.setChapterNumbers(numbers, for: mangaID)
                    }
                    // The Work exists now (adding to the Library minted it). ComicInfo seeds
                    // its mode only if it has none, so the first file of a series with a
                    // usable `Manga` value wins (ADR-0026).
                    if let mode = record.comicInfo?.readingMode,
                       let workID = self.works?.workId(for: ListingKey(sourceId: LocalSource.sourceID,
                                                                       mangaId: mangaID)) {
                        self.readingModes?.seed(mode, for: workID)
                    }
                }
            } else if case .duplicate(let itemId) = result {
                errors.append(await duplicateMessage(fileName: url.lastPathComponent, itemId: itemId, local: local))
            }
        } catch {
            if accessing { url.stopAccessingSecurityScopedResource() }
            if case LocalImportError.cancelled = error {
                // User cancellation is intentionally silent.
            } else {
                errors.append("\(url.lastPathComponent): \(Self.message(for: error))")
            }
        }
        if shouldDelete { Self.deleteIfOwned(url, by: containerRoot) }
        completedFiles += 1
    }

    private func duplicateMessage(fileName: String, itemId: String, local: LocalLibraryStore) async -> String {
        if await local.isLegacyRasterPDF(itemId: itemId) {
            return "\(fileName): Already in your library as an older import. Delete it and import again for sharp pages."
        }
        return "\(fileName): Already in your library"
    }

    func importOpenedURL(_ url: URL) {
        guard url.isFileURL else { return }
        openedURLs.insert(url.standardizedFileURL)
        importFiles([url])
    }

    private static func deleteIfOwned(_ url: URL, by root: URL) {
        let candidate = url.standardizedFileURL
        let container = root.standardizedFileURL
        let prefix = container.path.hasSuffix("/") ? container.path : container.path + "/"
        guard candidate.path.hasPrefix(prefix) else { return }
        try? FileManager.default.removeItem(at: candidate)
    }

    /// Synchronous facade for deterministic launch fixtures; it still executes the exact
    /// asynchronous importer used by the Files picker and waits for every result.
    func importFilesAndWait(_ urls: [URL]) async {
        importFiles(urls)
        while isImporting {
            await task?.value
        }
    }

    func cancel() {
        task?.cancel()
        let queued = pendingURLs
        pendingURLs.removeAll()
        for url in queued where openedURLs.remove(url.standardizedFileURL) != nil {
            Self.deleteIfOwned(url, by: containerRoot)
        }
    }

    static func message(for error: Error) -> String {
        if case LocalImportError.noImages = error { return "No images found" }
        if case LocalImportError.unreadableArchive = error { return "Not a supported archive" }
        if case LocalImportError.unreadablePDF = error { return "Could not read this PDF" }
        if case LocalImportError.passwordProtectedPDF = error { return "This PDF is password-protected" }
        if case LocalImportError.cancelled = error { return "Import cancelled" }
        if case LocalImportError.insufficientSpace = error { return "Not enough storage available" }
        if case LocalImportError.passwordProtectedArchive = error { return "Password-protected RAR archives aren’t supported." }
        if case LocalImportError.multiVolumeArchive = error { return "Multi-volume RAR archives aren’t supported." }
        if case LocalImportError.unreadableRAR = error { return "Could not read this RAR archive" }
        return error.localizedDescription
    }
}
