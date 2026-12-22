import Foundation
import WidgetKit

@MainActor
protocol WidgetReloading { func reloadAllTimelines() }

@MainActor
struct WidgetCenterReloader: WidgetReloading {
    func reloadAllTimelines() { WidgetCenter.shared.reloadAllTimelines() }
}

@MainActor
final class WidgetSnapshotPublisher {
    private let builder: WidgetSnapshotBuilder
    private let directory: URL?
    private let cache: ImageCache
    private let registry: SourceRegistry
    private let reloader: any WidgetReloading
    private var generation = 0
    private var coverTask: Task<Void, Never>?

    init(builder: WidgetSnapshotBuilder, directory: URL?, cache: ImageCache, registry: SourceRegistry,
         reloader: any WidgetReloading) {
        self.builder = builder
        self.directory = directory
        self.cache = cache
        self.registry = registry
        self.reloader = reloader
    }

    static func groupDirectory() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.Elias-Magdaleno.Manga-Reader")?
            .appendingPathComponent("Library/Application Support/Widgets", isDirectory: true)
    }

    /// The text commit is synchronous so the scheduler can safely complete its background task.
    func publish(budget: RefreshBudget) {
        guard let directory else { return }
        generation += 1
        let current = generation
        coverTask?.cancel()
        var built = builder.build(now: .now)
        let coversDirectory = directory.appendingPathComponent("covers", isDirectory: true)
        try? FileManager.default.createDirectory(at: coversDirectory, withIntermediateDirectories: true)
        let requests = Dictionary(built.covers.map { ($0.workID, $0) }, uniquingKeysWith: { first, _ in first })
        attachExistingCovers(to: &built.snapshot, requests: requests, directory: coversDirectory)
        guard writeIfChanged(built.snapshot, directory: directory) else { return }
        collectCovers(snapshot: built.snapshot, directory: coversDirectory)
        let snapshot = built.snapshot
        coverTask = Task { [weak self] in
            guard let self else { return }
            var completed = snapshot
            for request in requests.values {
                guard !Task.isCancelled, generation == current, hasTime(budget) else { break }
                let file = coversDirectory.appendingPathComponent(request.fileName)
                if FileManager.default.fileExists(atPath: file.path) { continue }
                let policy = registry.coverImagePolicy(for: request.sourceID)
                guard let image = await cache.cachedImage(for: request.url, pagePolicy: policy) else { continue }
                let data = await Task.detached(priority: .utility) { WidgetCoverRenderer.jpeg(image) }.value
                guard !Task.isCancelled, generation == current, hasTime(budget), let data else { break }
                try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
            guard !Task.isCancelled, generation == current else { return }
            attachExistingCovers(to: &completed, requests: requests, directory: coversDirectory)
            _ = writeIfChanged(completed, directory: directory)
            collectCovers(snapshot: completed, directory: coversDirectory)
        }
    }

    func waitForCovers() async { await coverTask?.value }

    private func hasTime(_ budget: RefreshBudget) -> Bool {
        if case .background(let deadline, _) = budget {
            return deadline.timeIntervalSinceNow > UpdateTuning.deadlineSafetyMargin
        }
        return true
    }

    private func attachExistingCovers(to snapshot: inout WidgetSnapshot, requests: [UUID: WidgetCoverRequest], directory: URL) {
        func attach(_ row: WidgetWorkRow) -> WidgetWorkRow {
            var row = row
            if !row.isRedacted, let request = requests[row.workId],
               FileManager.default.fileExists(atPath: directory.appendingPathComponent(request.fileName).path) {
                row.coverFile = request.fileName
            }
            return row
        }
        snapshot.continueReading = snapshot.continueReading.map(attach)
        snapshot.newChapters = snapshot.newChapters.map(attach)
    }

    /// False means the text commit failed; no cover work or garbage collection is then safe.
    private func writeIfChanged(_ snapshot: WidgetSnapshot, directory: URL) -> Bool {
        let url = directory.appendingPathComponent("snapshot.json")
        if let previous = WidgetSnapshot.read(from: url), snapshot.hasSameContent(as: previous) { return true }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try encoder.encode(snapshot).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            reloader.reloadAllTimelines()
            return true
        } catch { return false }
    }

    private func collectCovers(snapshot: WidgetSnapshot, directory: URL) {
        let referenced = Set((snapshot.continueReading + snapshot.newChapters).compactMap(\.coverFile))
        for url in (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        where !referenced.contains(url.lastPathComponent) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
