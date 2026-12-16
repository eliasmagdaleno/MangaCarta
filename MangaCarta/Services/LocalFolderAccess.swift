import Foundation

enum LocalFolderAccessError: Error, Equatable { case permissionLost, unavailable }

protocol LocalFolderAccessing: Sendable {
    func makeBookmark(for url: URL) throws -> Data
    func open(_ bookmark: Data) throws -> LocalFolderLease
}

/// The system boundary lets tests exercise permission loss and stale renewal without a Files provider.
protocol LocalFolderResourceAccessing: Sendable {
    func resolve(_ bookmark: Data) throws -> (url: URL, isStale: Bool)
    func start(_ url: URL) -> Bool
    func stop(_ url: URL)
    func bookmark(_ url: URL) throws -> Data
}

/// Shared across cancellation and cleanup paths. The lock protects the one stop operation.
final class LocalFolderLease: @unchecked Sendable {
    let url: URL
    let refreshedBookmark: Data?
    private let lock = NSLock()
    private var stop: (@Sendable () -> Void)?

    init(url: URL, refreshedBookmark: Data?, stop: @escaping @Sendable () -> Void) {
        self.url = url
        self.refreshedBookmark = refreshedBookmark
        self.stop = stop
    }

    func close() {
        let action = lock.withLock {
            let action = stop
            stop = nil
            return action
        }
        action?()
    }

    deinit { close() }
}

struct LocalFolderAccess: LocalFolderAccessing {
    private let resource: any LocalFolderResourceAccessing

    init(resource: any LocalFolderResourceAccessing = SystemLocalFolderResource()) {
        self.resource = resource
    }

    func makeBookmark(for url: URL) throws -> Data {
        guard resource.start(url) else { throw LocalFolderAccessError.permissionLost }
        defer { resource.stop(url) }
        do { return try resource.bookmark(url) } catch { throw LocalFolderAccessError.unavailable }
    }

    func open(_ bookmark: Data) throws -> LocalFolderLease {
        let resolved: (url: URL, isStale: Bool)
        do { resolved = try resource.resolve(bookmark) } catch { throw LocalFolderAccessError.permissionLost }
        let url = resolved.url
        guard resource.start(url) else { throw LocalFolderAccessError.permissionLost }
        do {
            let refreshed = resolved.isStale ? try resource.bookmark(url) : nil
            return LocalFolderLease(url: url, refreshedBookmark: refreshed, stop: { resource.stop(url) })
        } catch {
            resource.stop(url)
            throw LocalFolderAccessError.unavailable
        }
    }
}

struct SystemLocalFolderResource: LocalFolderResourceAccessing {
    func resolve(_ bookmark: Data) throws -> (url: URL, isStale: Bool) {
        var stale = false
        let url = try URL(resolvingBookmarkData: bookmark, options: [.withoutUI], bookmarkDataIsStale: &stale)
        return (url, stale)
    }
    func start(_ url: URL) -> Bool { url.startAccessingSecurityScopedResource() }
    func stop(_ url: URL) { url.stopAccessingSecurityScopedResource() }
    func bookmark(_ url: URL) throws -> Data { try url.bookmarkData(options: []) }
}
