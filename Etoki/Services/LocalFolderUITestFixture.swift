#if DEBUG
import Foundation

enum LocalFolderUITestFixture {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-uitest-local-folder") }
    static var state: String { ProcessInfo.processInfo.environment["ETOKI_FOLDER_STATE"] ?? "none" }
    static let access = FixtureFolderAccess()
    @MainActor static var folder: URL?

    @MainActor static func prepare(directory: URL) throws {
        let url = directory.appendingPathComponent("Comics")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        guard let encoded = ProcessInfo.processInfo.environment["MANGACARTA_UI_FIXTURE_BASE64"],
              let data = Data(base64Encoded: encoded) else { throw CocoaError(.fileReadCorruptFile) }
        try data.write(to: url.appendingPathComponent("Book.cbz"))
        folder = url
        access.revoked = false
    }

    @MainActor static func choose(_ coordinator: LocalFolderCoordinator) async {
        access.revoked = false
        if let folder { await coordinator.choose(folder) }
    }

    @MainActor static func seed(_ coordinator: LocalFolderCoordinator) async {
        coordinator.returnToForeground()
        guard state != "none", let folder else { coordinator.launch(); return }
        await choose(coordinator)
        guard state != "asking" else { return }
        if state == "scanning" {
            Task { await coordinator.confirmImports() }
            return
        }
        await coordinator.confirmImports()
        if state == "missing" { try? FileManager.default.removeItem(at: folder.appendingPathComponent("Book.cbz")) }
        if state == "waiting" { try? Data().write(to: folder.appendingPathComponent(".Cloud.cbz.icloud")) }
        if state == "lost" { access.revoked = true }
        coordinator.scan(.launch)
        await coordinator.waitUntilIdle()
    }
}

final class FixtureFolderAccess: LocalFolderAccessing, @unchecked Sendable {
    private let lock = NSLock()
    private var isRevoked = false
    var revoked: Bool {
        get { lock.withLock { isRevoked } }
        set { lock.withLock { isRevoked = newValue } }
    }
    func makeBookmark(for url: URL) throws -> Data { Data(url.path.utf8) }
    func open(_ bookmark: Data) throws -> LocalFolderLease {
        guard !revoked, let path = String(data: bookmark, encoding: .utf8) else { throw LocalFolderAccessError.permissionLost }
        return LocalFolderLease(url: URL(fileURLWithPath: path), refreshedBookmark: nil, stop: {})
    }
}
#endif
