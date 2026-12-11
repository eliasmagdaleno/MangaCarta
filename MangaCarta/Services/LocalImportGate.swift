import Foundation

/// FIFO like RARDecodeGate, but cancelled waiters leave immediately. The decoder gate keeps
/// its existing nonthrowing API; imports must not keep cancelled Files URLs queued behind it.
actor LocalImportGate {
    private struct Waiter {
        let id: UUID
        let continuation: CheckedContinuation<Void, Error>
    }
    private var busy = false
    private var waiters: [Waiter] = []
    var waiterCount: Int { waiters.count }
    var isBusy: Bool { busy }

    func acquire() async throws {
        try Task.checkCancellation()
        if !busy { busy = true; return }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                if Task.isCancelled { continuation.resume(throwing: CancellationError()) }
                else { waiters.append(Waiter(id: id, continuation: continuation)) }
            }
        } onCancel: {
            Task { await self.cancel(id) }
        }
        // A cancellation racing with handoff owns the permit now; the caller releases it.
    }

    private func cancel(_ id: UUID) {
        guard let index = waiters.firstIndex(where: { $0.id == id }) else { return }
        waiters.remove(at: index).continuation.resume(throwing: CancellationError())
    }

    func release() {
        if waiters.isEmpty { busy = false }
        else { waiters.removeFirst().continuation.resume() }
    }
}
