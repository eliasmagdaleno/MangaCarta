import Foundation
import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct LocalImportMessage: Identifiable {
    enum Kind { case error, notice }
    let id = UUID()
    let text: String
    let kind: Kind
}

extension UTType {
    static let mangaCartaCBZ = UTType(importedAs: "com.mangacarta.cbz", conformingTo: .zip)
    static let mangaCartaCBR = UTType(importedAs: "com.mangacarta.cbr", conformingTo: .data)
}

extension LocalImportViewModel {
    /// The one list every Files picker uses. Another comic app can own `.cbz` or `.cbr` on a
    /// device, and Files then greys out a picker that names only Etoki's types. So this also takes
    /// every type the system knows for those extensions, whichever app declares it.
    static let allowedContentTypes = pickerTypes { fileExtension in
        UTType.types(tag: fileExtension, tagClass: .filenameExtension, conformingTo: nil)
    }

    nonisolated static func pickerTypes(declaredFor declared: (String) -> [UTType]) -> [UTType] {
        var types: [UTType] = [.zip, .mangaCartaCBZ, .mangaCartaCBR, .pdf, .epub]
        for type in ["cbz", "cbr", "rar"].flatMap(declared) where !type.isDynamic && !types.contains(type) {
            types.append(type)
        }
        return types
    }
}

@MainActor
final class LocalImportViewModel: ObservableObject {
    @Published private(set) var isImporting = false
    @Published private(set) var current: LocalImportProgress?
    @Published private(set) var completedFiles = 0
    @Published private(set) var totalFiles = 0
    @Published private(set) var messages: [LocalImportMessage] = []
    var errors: [String] { messages.filter { $0.kind == .error }.map(\.text) }
    var notices: [String] { messages.filter { $0.kind == .notice }.map(\.text) }

    private var task: Task<Void, Never>?
    private var runID = 0
    private var progressID: UUID?
    private var pendingURLs: [URL] = []
    private var openedURLs: Set<URL> = []
    private var local: LocalLibraryStore = .shared
    private weak var library: LibraryStore?
    private weak var works: WorkStore?
    private weak var readingModes: ReadingModeStore?
    private weak var details: LocalDetailsStore?
    var importFinished: ((Int) -> Void)?

    private let containerRoot: URL
    private let announce: @MainActor (String) -> Void

    init(containerRoot: URL = URL(fileURLWithPath: NSHomeDirectory()),
         announce: @escaping @MainActor (String) -> Void = { UIAccessibility.post(notification: .announcement, argument: $0) }) {
        self.containerRoot = containerRoot.standardizedFileURL
        self.announce = announce
    }

    func configure(registry: SourceRegistry, library: LibraryStore, works: WorkStore,
                   readingModes: ReadingModeStore, details: LocalDetailsStore? = nil) {
        if let source = registry.source(id: LocalSource.sourceID) as? LocalSource {
            local = source.store
        }
        self.library = library
        self.works = works
        self.readingModes = readingModes
        self.details = details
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
        messages = []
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
                    self.announceBatchResult()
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
        let progressID = UUID()
        self.progressID = progressID
        do {
            let outcome = try await local.importArchiveOutcome(at: url) { [weak self] progress in
                Task { @MainActor [weak self] in
                    guard let self, self.progressID == progressID else { return }
                    self.current = progress
                }
            }
            if accessing { url.stopAccessingSecurityScopedResource() }
            if case .imported(let record) = outcome.result {
                if outcome.skippedPageCount > 0 {
                    let pages = outcome.skippedPageCount == 1 ? "1 page that has" : "\(outcome.skippedPageCount) pages that have"
                    addMessage("\(url.lastPathComponent): imported without \(pages) no picture.", kind: .notice)
                }
                if let library {
                    await LocalImportRegistrar(library: library, works: works, readingModes: readingModes, details: details)
                        .register(record, in: local)
                }
            } else if case .duplicate(let itemId) = outcome.result, let record = await local.record(itemId: itemId),
                      let library, library.item(for: ListingKey(sourceId: LocalSource.sourceID,
                                                                mangaId: LocalImportRegistrar.mangaID(for: record))) == nil {
                // On the device but not in the Library, as after restoring a backup made without it.
                await LocalImportRegistrar(library: library, works: works, readingModes: readingModes, details: details)
                    .register(record, in: local)
            } else if case .duplicate(let itemId) = outcome.result {
                addMessage(await duplicateMessage(fileName: url.lastPathComponent, itemId: itemId, local: local), kind: .error)
            }
        } catch {
            if accessing { url.stopAccessingSecurityScopedResource() }
            if case LocalImportError.cancelled = error {
                // User cancellation is intentionally silent.
            } else {
                addMessage("\(url.lastPathComponent): \(Self.message(for: error))", kind: .error)
            }
        }
        if shouldDelete { Self.deleteIfOwned(url, by: containerRoot) }
        self.progressID = nil
        completedFiles += 1
    }

    func addMessage(_ text: String, kind: LocalImportMessage.Kind) {
        messages.append(LocalImportMessage(text: text, kind: kind))
    }

    private func announceBatchResult() {
        guard !messages.isEmpty else { return }
        announce(messages.map(\.text).joined(separator: ". "))
    }

    func dismissMessages() { messages = [] }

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
        if case LocalImportError.protectedEPUB = error { return "This EPUB is copy-protected, so Etoki can’t import it." }
        if case LocalImportError.reflowableEPUB = error { return "This EPUB is a reflowable text book; Etoki supports image-based comic EPUBs." }
        if case LocalImportError.externalEPUBPages = error { return "This EPUB’s pages aren’t inside the file." }
        if case LocalImportError.oversizedEPUB = error { return "This EPUB is too large to import." }
        if case LocalImportError.unreadableEPUB = error { return "Could not read this EPUB." }
        return error.localizedDescription
    }
}
