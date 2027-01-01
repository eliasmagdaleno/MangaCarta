//
//  DownloadBackgroundRun.swift
//  Etoki
//
//  Lets chosen downloads carry on after the app is left (ADR-0034, Amendment 1). iOS 26 shows the
//  progress itself, in the Dynamic Island and on the Lock Screen, and can stop the run at any time.
//

import BackgroundTasks
import Foundation

/// One run at a time, asked for while the app is on screen.
@MainActor
protocol DownloadBackgroundRunning: AnyObject {
    /// Asked for, and not over yet.
    var isHeld: Bool { get }
    /// iOS has started it, so the app keeps running when it is left.
    var isRunning: Bool { get }
    /// `started` may never come. `stopped` means iOS, or the reader through iOS, ended the run.
    func begin(_ progress: DownloadRunProgress, started: @escaping @MainActor () -> Void,
               stopped: @escaping @MainActor () -> Void)
    func report(_ progress: DownloadRunProgress)
    func end(success: Bool)
}

/// What the Lock Screen shows. It never names a title: anyone holding the phone can read it.
struct DownloadRunProgress: Equatable {
    static let title = "Downloading chapters"
    static let unitsPerChapter = 100

    var finished: Int
    var waiting: Int
    /// How much of the current chapter is here, from 0 to 1.
    var part: Double = 0
    var hold: DownloadHold?

    var total: Int { finished + waiting }
    var subtitle: String { hold?.message ?? "\(finished) of \(total) finished" }
    var totalUnits: Int64 { Int64(total * Self.unitsPerChapter) }
    /// A chapter is finished only once its files are in place, so its last page is not the end.
    var completedUnits: Int64 {
        let current = min(Int(part * Double(Self.unitsPerChapter)), Self.unitsPerChapter - 1)
        return Int64(finished * Self.unitsPerChapter + (waiting > 0 ? max(current, 0) : 0))
    }
}

enum DownloadBackgroundRun {
    /// `nil` before iOS 26, where downloads only get the short time iOS gives every app.
    @MainActor static func system() -> (any DownloadBackgroundRunning)? {
#if compiler(>=6.2)
        if #available(iOS 26.0, *) { return ContinuedDownloadRun() }
#endif
        return nil
    }
}

#if compiler(>=6.2)
@available(iOS 26.0, *)
@MainActor
private final class ContinuedDownloadRun: DownloadBackgroundRunning {
    /// Matches the wildcard in Info.plist. Each run needs its own ending, because registering the
    /// same identifier twice ends the app.
    private static let prefix = "Elias-Magdaleno.Manga-Reader.downloads."

    private var identifier: String?
    private var task: BGContinuedProcessingTask?
    private var progress = DownloadRunProgress(finished: 0, waiting: 0)
    private var started: (@MainActor () -> Void)?
    private var stopped: (@MainActor () -> Void)?

    var isHeld: Bool { identifier != nil }
    var isRunning: Bool { task != nil }

    func begin(_ progress: DownloadRunProgress, started: @escaping @MainActor () -> Void,
               stopped: @escaping @MainActor () -> Void) {
        guard identifier == nil else { return }
        let id = Self.prefix + UUID().uuidString
        let registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: .main) { [weak self] task in
            MainActor.assumeIsolated {
                guard let self else { return task.setTaskCompleted(success: true) }
                self.launched(task, id: id)
            }
        }
        guard registered else { return }
        let request = BGContinuedProcessingTaskRequest(identifier: id, title: DownloadRunProgress.title,
                                                       subtitle: progress.subtitle)
        // Refused, for example when background refresh is off: downloads still run while the app is open.
        do { try BGTaskScheduler.shared.submit(request) } catch { return }
        identifier = id
        self.progress = progress
        self.started = started
        self.stopped = stopped
    }

    func report(_ progress: DownloadRunProgress) {
        let old = self.progress
        self.progress = progress
        guard let task, old != progress else { return }
        task.progress.totalUnitCount = progress.totalUnits
        task.progress.completedUnitCount = progress.completedUnits
        if old.subtitle != progress.subtitle { task.updateTitle(DownloadRunProgress.title, subtitle: progress.subtitle) }
    }

    func end(success: Bool) {
        guard let identifier else { return }
        if let task {
            task.expirationHandler = nil
            task.setTaskCompleted(success: success)
        } else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
        }
        forget()
    }

    private func launched(_ task: BGTask, id: String) {
        guard id == identifier, let task = task as? BGContinuedProcessingTask else {
            return task.setTaskCompleted(success: true)
        }
        self.task = task
        task.expirationHandler = { [weak self] in Task { @MainActor in self?.expire(id) } }
        task.progress.totalUnitCount = progress.totalUnits
        task.progress.completedUnitCount = progress.completedUnits
        task.updateTitle(DownloadRunProgress.title, subtitle: progress.subtitle)
        started?()
    }

    private func expire(_ id: String) {
        guard id == identifier, let task else { return }
        let stopped = stopped
        forget()
        // Work stops before iOS is told, because the app may be suspended straight after.
        stopped?()
        task.setTaskCompleted(success: false)
    }

    private func forget() {
        identifier = nil
        task = nil
        started = nil
        stopped = nil
    }
}
#endif
