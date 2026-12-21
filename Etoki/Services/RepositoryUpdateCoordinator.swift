import Foundation

enum AutomaticUpdateSkip: Equatable {
    case notSigned, keyNoticePending, notNewer, sourceMissing, busy
}

enum AutomaticUpdateResult: Equatable {
    case applied(version: Int)
    case needsApproval(Set<SourceDisclosure>)
    case skipped(AutomaticUpdateSkip)
    case failed(String)
}

@MainActor
final class RepositoryUpdateCoordinator {
    // Enabled only by the final commit of slice 3.
    static let isAvailable = true
    static let settingsKey = "settings.automaticSourceUpdates"

    static func isEnabled(in defaults: UserDefaults) -> Bool {
        defaults.object(forKey: settingsKey) == nil || defaults.bool(forKey: settingsKey)
    }

    private let installer: ExtensionInstaller
    private let isEnabled: () -> Bool
    private let now: () -> Date
    private var foreground: Task<Void, Never>?
    private var foregroundID: UUID?
    private var isRunning = false

    init(installer: ExtensionInstaller, isEnabled: @escaping () -> Bool, now: @escaping () -> Date = Date.init) {
        self.installer = installer
        self.isEnabled = isEnabled
        self.now = now
    }

    func startForeground() {
        guard foreground == nil else { return }
        let id = UUID()
        foregroundID = id
        foreground = Task { [weak self] in
            await self?.run(deadline: nil)
            if self?.foregroundID == id { self?.foreground = nil }
        }
    }

    func stopForeground() {
        foreground?.cancel()
        foregroundID = nil
        foreground = nil
    }

    func run(deadline: Date?) async {
        guard Self.isAvailable, isEnabled(), !isRunning, !Task.isCancelled else { return }
        isRunning = true
        defer { isRunning = false }
        let repositories = installer.store.repositories.sorted { $0.id.uuidString < $1.id.uuidString }
        for repository in repositories {
            guard !Task.isCancelled, isEnabled(), hasTime(until: deadline) else { return }
            guard !installer.isBusy(repository.id), repository.state == .active, repository.boundKey != nil,
                  !(repository.rotationNotices ?? []).contains(where: { !$0.acknowledged }) else { continue }
            if let attempt = repository.lastAutomaticCheckAt,
               now().timeIntervalSince(attempt) < UpdateTuning.repositoryCheckInterval { continue }
            do {
                if case .movedPermanently(let destination) = try await installer.refresh(repository.id) {
                    throw ExtensionInstallError.indexMoved(from: repository.indexURL, to: destination)
                }
                guard !Task.isCancelled else { return }
                // Count completed checks and host failures, but leave cancelled
                // checks eligible for the next foreground/background attempt.
                try installer.store.commit {
                    $0.repositories[repository.id]?.lastAutomaticCheckAt = now()
                    $0.repositories[repository.id]?.lastAutomaticError = nil
                }
                let bundles = installer.store.snapshot.bundles.values
                    .filter { $0.repositoryID == repository.id }.map(\.bundleId).sorted()
                for bundle in bundles {
                    guard !Task.isCancelled, isEnabled(), hasTime(until: deadline) else { return }
                    _ = await installer.applyAutomaticUpdate(bundle, in: repository.id)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                let message = Self.failureMessage(for: error)
                try? installer.store.commit {
                    $0.repositories[repository.id]?.lastAutomaticCheckAt = now()
                    $0.repositories[repository.id]?.lastAutomaticError = message
                }
            }
        }
    }

    private func hasTime(until deadline: Date?) -> Bool {
        deadline.map { $0.timeIntervalSince(now()) >= 5 } ?? true
    }

    /// Deliberately maps to reader-facing copy, never arbitrary descriptions from a server/error.
    static func failureMessage(for error: Error) -> String {
        if error is URLError || error is RepositoryTransportError {
            return "The repository could not be reached. Try again later."
        }
        if error is RepositoryIndexError {
            return "The repository index could not be verified. Try again after the repository is published."
        }
        if let error = error as? ExtensionInstallError {
            switch error {
            case .scriptDigestMismatch:
                return "The downloaded engine did not match the repository. The installed version was kept."
            case .trust:
                return "The repository signing key could not be verified. Refresh it in Settings."
            case .declarationRejected, .updateRefused, .lifecycle:
                return "The Source declaration could not be accepted. The installed version was kept."
            case .persistence:
                return "The update could not be saved. The installed version was kept."
            case .changedDuringUpdate:
                return "The installed Sources changed during the update. Refresh and try again."
            case .operationInProgress:
                return "A repository update is already running. Try again when it finishes."
            default: break
            }
        }
        return "The update could not be completed. The installed version was kept."
    }
}

@MainActor
final class RepositoryUpdateHandle {
    weak var coordinator: RepositoryUpdateCoordinator?
}
