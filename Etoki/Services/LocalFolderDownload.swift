import Foundation

/// Only waiting iCloud files use this preliminary read. The asynchronous coordination
/// downloads away from LocalLibraryStore's actor, without retaining or copying the bytes.
final class LocalFolderDownload: @unchecked Sendable {
    private let coordinator = NSFileCoordinator()
    private let queue = OperationQueue()
    private let lock = NSLock()
    private var cancelled = false

    static func prepare(_ url: URL) async throws {
        try await LocalFolderDownload().read(url)
    }

    private func read(_ url: URL) async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                lock.withLock {
                    guard !cancelled else {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    let intent = NSFileAccessIntent.readingIntent(with: url, options: [])
                    coordinator.coordinate(with: [intent], queue: queue) { error in
                        if let error {
                            continuation.resume(throwing: error)
                        } else {
                            continuation.resume()
                        }
                    }
                }
            }
            try Task.checkCancellation()
        } onCancel: {
            self.lock.withLock {
                self.cancelled = true
                self.coordinator.cancel()
            }
        }
    }
}
