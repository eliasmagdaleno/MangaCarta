import Foundation
import WidgetKit
import UIKit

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
    private let reloader: any WidgetReloading
    private let writer: (Data, URL) throws -> Void
    private let render: @Sendable (UIImage) -> Data?
    private var generation = 0
    private var coverTask: Task<Void, Never>?

    init(builder: WidgetSnapshotBuilder, directory: URL?, cache: ImageCache,
         reloader: any WidgetReloading,
         render: @escaping @Sendable (UIImage) -> Data? = WidgetCoverRenderer.jpeg,
         writer: @escaping (Data, URL) throws -> Void = { data, url in
             try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
         }) {
        self.render = render
        self.writer = writer
        self.builder = builder
        self.directory = directory
        self.cache = cache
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
        // A Work in both lists asks twice for the same files.
        var seen: Set<String> = []
        let ordered = built.covers.filter { seen.insert($0.fileName).inserted }
        let requests = Dictionary(grouping: ordered, by: \.workID)
        attachExistingCovers(to: &built.snapshot, requests: requests, directory: coversDirectory)
        guard writeIfChanged(built.snapshot, directory: directory) else { return }
        collectCovers(snapshot: built.snapshot, directory: coversDirectory)
        let snapshot = built.snapshot
        coverTask = Task { [weak self] in
            guard let self else { return }
            var completed = snapshot
            var settled: Set<UUID> = []
            for request in ordered where !settled.contains(request.workID) {
                guard !Task.isCancelled, generation == current, hasTime(budget) else { break }
                let file = coversDirectory.appendingPathComponent(request.fileName)
                // The best image a Work already has settles it; its second choice is not rendered.
                guard !FileManager.default.fileExists(atPath: file.path) else {
                    settled.insert(request.workID)
                    continue
                }
                let data = await thumbnail(for: request)
                guard !Task.isCancelled, generation == current, hasTime(budget) else { break }
                guard let data else { continue }
                try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                settled.insert(request.workID)
            }
            guard !Task.isCancelled, generation == current else { return }
            attachExistingCovers(to: &completed, requests: requests, directory: coversDirectory)
            guard writeIfChanged(completed, directory: directory) else { return }
            collectCovers(snapshot: completed, directory: coversDirectory)
        }
    }

    /// Nil when the app has not loaded this cover yet, or it cannot be made small enough.
    private func thumbnail(for request: WidgetCoverRequest) async -> Data? {
        guard let image = await cache.cachedImage(for: request.url, pagePolicy: request.pagePolicy) else { return nil }
        let render = self.render
        return await Task.detached(priority: .utility) { render(image) }.value
    }

    func waitForCovers() async { await coverTask?.value }

    private func hasTime(_ budget: RefreshBudget) -> Bool {
        if case .background(let deadline, _) = budget {
            return deadline.timeIntervalSinceNow > UpdateTuning.deadlineSafetyMargin
        }
        return true
    }

    private func attachExistingCovers(to snapshot: inout WidgetSnapshot, requests: [UUID: [WidgetCoverRequest]], directory: URL) {
        func attach(_ row: WidgetWorkRow) -> WidgetWorkRow {
            var row = row
            if !row.isRedacted, let request = requests[row.workId]?.first(where: {
                FileManager.default.fileExists(atPath: directory.appendingPathComponent($0.fileName).path)
            }) {
                row.coverFile = request.fileName
            }
            return row
        }
        snapshot.continueReading = snapshot.continueReading.map(attach)
        snapshot.newChapters = snapshot.newChapters.map(attach)
    }

    /// Failed commits purge published data and reload once when anything was removed.
    private func writeIfChanged(_ snapshot: WidgetSnapshot, directory: URL) -> Bool {
        let url = directory.appendingPathComponent("snapshot.json")
        if let previous = WidgetSnapshot.read(from: url), snapshot.hasSameContent(as: previous) { return true }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try writer(encoder.encode(snapshot), url)
            reloader.reloadAllTimelines()
            return true
        } catch {
            let covers = directory.appendingPathComponent("covers")
            let files = ((try? FileManager.default.contentsOfDirectory(at: covers, includingPropertiesForKeys: nil)) ?? []) + [url]
            var removed = false
            for file in files where FileManager.default.fileExists(atPath: file.path) {
                do { try FileManager.default.removeItem(at: file); removed = true } catch { }
            }
            if removed { reloader.reloadAllTimelines() }
            return false
        }
    }

    private func collectCovers(snapshot: WidgetSnapshot, directory: URL) {
        let referenced = Set((snapshot.continueReading + snapshot.newChapters).compactMap(\.coverFile))
        for url in (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        where !referenced.contains(url.lastPathComponent) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
