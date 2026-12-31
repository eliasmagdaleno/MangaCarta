import Foundation

/// The backup page's model: saves every store before a backup, and holds what waits for the next
/// launch.
@MainActor
final class LibraryBackupController: ObservableObject {
    @Published private(set) var isRestoreWaiting: Bool
    @Published private(set) var previous: LibraryBackup?
    /// Why this launch's restore did not happen, until the reader has seen it.
    @Published var restoreProblem: String?

    private let service: LibraryBackupService
    private let saveStores: () -> Void

    init(service: LibraryBackupService, outcome: RestoreOutcome = .nothingStaged, saveStores: @escaping () -> Void) {
        self.service = service
        self.saveStores = saveStores
        isRestoreWaiting = service.hasStagedRestore
        previous = service.previous
        restoreProblem = outcome.message
    }

    func makeBackup() throws -> Data {
        saveStores()
        return try service.encoded(service.make())
    }

    /// Reads a file the reader picked, which may live outside the app's own folder.
    func read(_ url: URL) throws -> LibraryBackup {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > LibraryBackupService.maximumSize {
            throw LibraryBackupError.tooLarge
        }
        guard let data = try? Data(contentsOf: url) else { throw LibraryBackupError.notABackup }
        return try service.read(data)
    }

    func restore(_ backup: LibraryBackup) throws {
        try service.stage(backup)
        isRestoreWaiting = true
    }

    func cancelRestore() {
        service.cancelStaged()
        isRestoreWaiting = service.hasStagedRestore
    }
}
