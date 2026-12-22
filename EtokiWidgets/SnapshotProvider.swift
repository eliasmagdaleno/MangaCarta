import SwiftUI
import WidgetKit

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    let directory: URL?
    var placeholder = false
}

struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: .now, snapshot: WidgetPreviewData.snapshot(), directory: nil, placeholder: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(context.isPreview
            ? SnapshotEntry(date: .now, snapshot: WidgetPreviewData.snapshot(), directory: nil) : read())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        completion(Timeline(entries: [read()], policy: .never))
    }

    private func read() -> SnapshotEntry {
        let directory = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.Elias-Magdaleno.Manga-Reader")?
            .appendingPathComponent("Library/Application Support/Widgets", isDirectory: true)
        return SnapshotEntry(date: .now, snapshot: WidgetSnapshotReader(directory: directory).read(), directory: directory)
    }
}
