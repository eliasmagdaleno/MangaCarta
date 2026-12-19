import Foundation

enum LocalFolderScanTrigger { case launch, foreground, reader }

enum LocalFolderStatus: Equatable {
    case none, idle
    case scanning(completed: Int, total: Int, fileName: String?)
    case needsConfirmation(files: Int, bytes: Int64)
    case needsFolder(LocalFolderAccessError)
}

/// Foreground import orchestration. Library registration belongs to the injected importer;
/// this object has no history, update, notification, or analytics dependency.
@MainActor
final class LocalFolderCoordinator: ObservableObject {
    @Published private(set) var status: LocalFolderStatus = .none
    @Published private(set) var errorMessage: String?
    @Published private(set) var waitingCount = 0
    @Published private(set) var newCount = 0
    @Published private(set) var isComplete = true
    @Published private(set) var isScanning = false
    var importsWereCancelled: Bool { readerCancelled }
    @Published private(set) var existingCopyIds: Set<String> = []
    var missingCount: Int {
        folder?.entries.filter { $0.isMissing && LocalFolderFilePresentation.hasCopy($0, existingIds: existingCopyIds) }.count ?? 0
    }
    var failedCount: Int {
        folder?.entries.filter {
            $0.failure != nil && LocalFolderFilePresentation.isVisible($0, loaded: true, existingIds: existingCopyIds)
        }.count ?? 0
    }
    var folder: LocalFolderRecord? { bookmarks.folders.first }

    private let bookmarks: LocalFolderBookmarkStore
    private let access: any LocalFolderAccessing
    private let scanner: @Sendable (URL) -> LocalFolderScanResult
    private let now: () -> Date
    private let existingItemIds: () async -> Set<String>
    private let hasRoom: (Int64) async -> Bool
    private let downloadWaitingFile: @Sendable (URL) async throws -> Void
    private let importer: (LocalFolderFile) async throws -> String
    private let waitForManualImport: () async throws -> Void
    private let deletion: (String) async throws -> Void
    private var task: Task<Void, Never>?
    private var inBackground = false
    private var didLaunch = false
    private var launchRequested = false
    private var resumeRequested = false
    private var confirmationTrigger: LocalFolderScanTrigger?
    private var activeTrigger: LocalFolderScanTrigger = .launch
    private var remainingFiles: [LocalFolderFile] = []
    private var readerCancelled = false

    init(bookmarks: LocalFolderBookmarkStore, initiallyInBackground: Bool = false, access: any LocalFolderAccessing = LocalFolderAccess(),
         scanner: @escaping @Sendable (URL) -> LocalFolderScanResult = { LocalFolderScanner().scan($0) },
         now: @escaping () -> Date = Date.init,
         existingItemIds: @escaping () async -> Set<String>, hasRoom: @escaping (Int64) async -> Bool,
         downloadWaitingFile: @escaping @Sendable (URL) async throws -> Void = LocalFolderDownload.prepare,
         importer: @escaping (LocalFolderFile) async throws -> String,
         waitForManualImport: @escaping () async throws -> Void = {},
         deletion: @escaping (String) async throws -> Void = { _ in throw CocoaError(.featureUnsupported) }) {
        self.inBackground = initiallyInBackground
        self.bookmarks = bookmarks
        self.access = access
        self.scanner = scanner
        self.now = now
        self.existingItemIds = existingItemIds
        self.hasRoom = hasRoom
        self.downloadWaitingFile = downloadWaitingFile
        self.importer = importer
        self.waitForManualImport = waitForManualImport
        self.deletion = deletion
        status = bookmarks.folders.isEmpty ? .none : .idle
    }

    convenience init(bookmarks: LocalFolderBookmarkStore, initiallyInBackground: Bool = false,
                     access: any LocalFolderAccessing = LocalFolderAccess(),
                     local: LocalLibraryStore, registrar: LocalImportRegistrar,
                     manualImportIsRunning: @escaping () -> Bool,
                     deletion: @escaping (String) async throws -> Void) {
        self.init(bookmarks: bookmarks, initiallyInBackground: initiallyInBackground, access: access,
            existingItemIds: { Set(await local.allRecords().map(\.itemId)) },
            hasRoom: { await local.hasRoom(for: $0) },
            importer: { file in
                let result = try await local.importArchive(at: file.url)
                let record: LocalItemRecord?
                let id: String
                switch result {
                case .imported(let imported): record = imported; id = imported.itemId
                case .duplicate(let itemId): record = await local.record(itemId: itemId); id = itemId
                }
                if let record { await registrar.register(record, in: local) }
                return id
            }, waitForManualImport: {
                while manualImportIsRunning() { try await Task.sleep(nanoseconds: 50_000_000) }
            }, deletion: deletion)
    }

    func choose(_ url: URL) async {
        task?.cancel()
        await waitUntilIdle()
        guard !inBackground else { return }
        isScanning = true
        task = Task {
            defer { finishRun() }
            do {
                let bookmark = try access.makeBookmark(for: url)
                let lease = try await open(bookmark)
                defer { lease.close() }
                let listing = await list(lease.url)
                try Task.checkCancellation()
                guard listing.isComplete || !listing.files.isEmpty else { throw LocalFolderAccessError.unavailable }
                let old = folder
                let paths = Set(listing.files.map(\.path))
                let kept = old.flatMap { record in
                    record.entries.contains { paths.contains($0.path) } ? record : nil
                }
                let record = LocalFolderRecord(id: kept?.id ?? UUID(),
                    bookmark: lease.refreshedBookmark ?? bookmark, displayName: url.lastPathComponent,
                    importsConfirmed: false, entries: kept?.entries ?? [])
                try bookmarks.save([record])
                status = .idle
            } catch is CancellationError { return } catch {
                // An unsuccessful choice says nothing about the folder already watched.
                errorMessage = error is LocalFolderAccessError ? "Etoki can't open that folder." : LocalImportViewModel.message(for: error)
                if folder == nil { status = .none }
                return
            }
            await run(.launch)
        }
        await waitUntilIdle()
    }

    func confirmImports() async {
        guard var record = folder else { return }
        let id = record.id
        let trigger = confirmationTrigger ?? activeTrigger
        do {
            record.importsConfirmed = true
            try bookmarks.save([record])
        } catch { show(error); return }
        readerCancelled = false
        await waitUntilIdle()
        guard folder?.id == id, folder?.importsConfirmed == true else { return }
        if !remainingFiles.isEmpty || status != .idle { scan(trigger) }
        await waitUntilIdle()
    }

    func scan(_ trigger: LocalFolderScanTrigger) {
        guard task == nil, folder != nil, !inBackground else { return }
        readerCancelled = false
        isScanning = true
        task = Task {
            await run(trigger)
            finishRun()
        }
    }

    private func finishRun() {
        task = nil
        isScanning = false
        if resumeRequested && !inBackground {
            resumeRequested = false
            scan(.foreground)
        }
    }

    func waitUntilIdle() async {
        while let running = task { await running.value }
    }

    func launch() {
        launchRequested = true
        guard !didLaunch, !inBackground else { return }
        didLaunch = true
        scan(.launch)
    }

    func returnToForeground() {
        guard inBackground else { return }
        inBackground = false
        guard launchRequested else { return }
        if !didLaunch { launch(); return }
        // Let the cancelled run release its lease before starting the return scan.
        if task != nil {
            resumeRequested = true
        } else {
            scan(.foreground)
        }
    }

    func suspendForBackground() {
        inBackground = true
        resumeRequested = false
        task?.cancel()
    }

    func cancelByReader() {
        readerCancelled = true
        confirmationTrigger = activeTrigger
        task?.cancel()
        guard var record = folder else { return }
        record.importsConfirmed = false
        do { try bookmarks.save([record]); showConfirmation() } catch { show(error) }
    }

    func stopWatching() {
        task?.cancel()
        do {
            try bookmarks.save([])
            status = .none
            waitingCount = 0
            remainingFiles = []
            confirmationTrigger = nil
        } catch { show(error) }
    }

    func importAgain(path: String) async {
        guard LocalFolderEntry.isRelativePath(path), task == nil else { return }
        isScanning = true
        task = Task {
            await run(.reader, onlyPath: path)
            finishRun()
        }
        await waitUntilIdle()
    }

    func deleteImportedCopy(itemId: String) async throws {
        try await deletion(itemId)
        await refreshExistingCopies()
    }

    func refreshExistingCopies() async {
        let ids = await existingItemIds()
        if existingCopyIds != ids { existingCopyIds = ids }
    }

    private func open(_ bookmark: Data) async throws -> LocalFolderLease {
        let access = access
        return try await Task.detached { try access.open(bookmark) }.value
    }

    private func list(_ root: URL) async -> LocalFolderScanResult {
        let scanner = scanner
        let listing = Task.detached { scanner(root) }
        return await withTaskCancellationHandler { await listing.value } onCancel: { listing.cancel() }
    }

    private func run(_ trigger: LocalFolderScanTrigger, onlyPath: String? = nil) async {
        guard let initial = folder else { return }
        activeTrigger = onlyPath == nil ? trigger : .launch
        errorMessage = nil
        newCount = 0
        do {
            let lease = try await open(initial.bookmark)
            defer { lease.close() }
            if let bookmark = lease.refreshedBookmark {
                try update(initial.id) { $0.bookmark = bookmark }
            }
            let listing = await list(lease.url)
            try Task.checkCancellation()
            guard listing.isComplete || !listing.files.isEmpty else { throw LocalFolderAccessError.unavailable }
            isComplete = listing.isComplete
            waitingCount = listing.files.filter(\.isWaiting).count
            let ids = await existingItemIds()
            if existingCopyIds != ids { existingCopyIds = ids }
            try Task.checkCancellation()
            guard let record = folder, record.id == initial.id else { return }
            let plan = LocalFolderReconciler.reconcile(entries: record.entries, scan: listing,
                existingItemIds: ids, isReaderScan: onlyPath == nil && trigger == .reader)
            try update(initial.id) { $0.entries = plan.entries }
            let files = onlyPath.map { path in listing.files.filter { $0.path == path } } ?? plan.imports
            remainingFiles = plan.imports
            if onlyPath != nil { confirmationTrigger = .launch }
            if !record.importsConfirmed && onlyPath == nil && !files.isEmpty {
                confirmationTrigger = trigger
                showConfirmation()
                return
            }
            for (index, file) in files.enumerated() {
                try Task.checkCancellation()
                try await waitForManualImport()
                try Task.checkCancellation()
                guard await hasRoom(file.size) else { throw LocalImportError.insufficientSpace }
                try Task.checkCancellation()
                status = .scanning(completed: index, total: files.count, fileName: file.url.lastPathComponent)
                try await copy(file, root: lease.url, folderId: initial.id)
                remainingFiles.removeAll { $0.path == file.path }
            }
            try Task.checkCancellation()
            try update(initial.id) { $0.lastScanAt = now() }
            if folder?.importsConfirmed == false {
                showConfirmation()
            } else {
                status = .idle
            }
        } catch is CancellationError {
            if readerCancelled && folder != nil {
                showConfirmation()
            } else {
                status = folder == nil ? .none : .idle
            }
        } catch { show(error) }
    }

    private func copy(_ file: LocalFolderFile, root: URL, folderId: UUID) async throws {
        do {
            // Validate again after waiting: an ancestor or file may have been replaced.
            let safeURL = try await Task.detached {
                try Self.validate(file.path, under: root, allowMissingLeaf: file.isWaiting)
            }.value
            try Task.checkCancellation()
            let safeFile = LocalFolderFile(url: safeURL, path: file.path, size: file.size,
                modifiedAt: file.modifiedAt, isWaiting: file.isWaiting)
            if file.isWaiting {
                try await downloadWaitingFile(safeURL)
                try Task.checkCancellation()
                // The provider wait is another opportunity for a path to be replaced.
                _ = try await Task.detached { try Self.validate(file.path, under: root) }.value
            }
            let id = try await importer(safeFile)
            // A successful commit is saved even if cancellation arrived during registration.
            try update(folderId) {
                $0.entries = LocalFolderReconciler.recordImport(file, itemId: id, entries: $0.entries)
            }
            existingCopyIds.insert(id)
            newCount += 1
        } catch is CancellationError {
            throw CancellationError()
        } catch LocalImportError.cancelled {
            throw CancellationError()
        } catch LocalImportError.insufficientSpace {
            throw LocalImportError.insufficientSpace
        } catch {
            try Task.checkCancellation()
            let rootAvailable = await Task.detached {
                (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) != nil
            }.value
            try Task.checkCancellation()
            guard rootAvailable else { throw LocalFolderAccessError.unavailable }
            let message = LocalImportViewModel.message(for: error)
            try update(folderId) {
                $0.entries = LocalFolderReconciler.recordFailure(file, message: message, entries: $0.entries)
            }
        }
    }

    private func update(_ id: UUID, _ edit: (inout LocalFolderRecord) -> Void) throws {
        guard var record = folder, record.id == id else { return }
        let previous = record
        edit(&record)
        if record != previous { try bookmarks.save([record]) }
    }

    private func showConfirmation() {
        let bytes = remainingFiles.reduce(Int64(0)) { sum, file in
            let (next, overflow) = sum.addingReportingOverflow(max(0, file.size))
            return overflow ? Int64.max : next
        }
        status = remainingFiles.isEmpty ? .idle : .needsConfirmation(files: remainingFiles.count, bytes: bytes)
    }

    private func show(_ error: Error) {
        guard folder != nil else { errorMessage = nil; status = .none; return }
        if let accessError = error as? LocalFolderAccessError, folder != nil {
            errorMessage = "Etoki can't open \(folder!.displayName) any more. Your imported comics are still here."
            status = .needsFolder(accessError)
        } else {
            errorMessage = LocalImportViewModel.message(for: error)
            if folder?.importsConfirmed == false {
                showConfirmation()
            } else {
                status = .idle
            }
        }
    }

    nonisolated static func validate(_ path: String, under root: URL, allowMissingLeaf: Bool = false) throws -> URL {
        guard LocalFolderEntry.isRelativePath(path) else { throw CocoaError(.fileReadInvalidFileName) }
        let root = root.resolvingSymlinksInPath().standardizedFileURL
        var url = root
        let components = path.split(separator: "/")
        for (index, component) in components.enumerated() {
            url.appendPathComponent(String(component))
            if (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil {
                throw CocoaError(.fileReadNoPermission)
            }
            if allowMissingLeaf, index == components.count - 1,
               !FileManager.default.fileExists(atPath: url.path) { break }
            let values = try url.resourceValues(forKeys: [.isSymbolicLinkKey])
            guard values.isSymbolicLink != true else { throw CocoaError(.fileReadNoPermission) }
        }
        let parts = url.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        guard parts.starts(with: root.pathComponents), parts.count > root.pathComponents.count else {
            throw CocoaError(.fileReadNoPermission)
        }
        return url
    }
}
