import Foundation
import UIKit

/// Read-only file access shared with the app's tests. No stores or network capabilities.
struct WidgetSnapshotReader {
    let directory: URL?

    func read() -> WidgetSnapshot? {
        guard let directory else { return nil }
        return WidgetSnapshot.read(from: directory.appendingPathComponent("snapshot.json"))
    }

    func coverURL(_ name: String?) -> URL? {
        guard let directory, let name, !name.isEmpty, name != ".", name != "..",
              !name.contains("/"), !name.contains("\\"), !name.contains(":"),
              (name as NSString).lastPathComponent == name else { return nil }
        return directory.appendingPathComponent("covers", isDirectory: true).appendingPathComponent(name)
    }

    func coverImage(for row: WidgetWorkRow) -> UIImage? {
        guard !row.isRedacted, let url = coverURL(row.coverFile) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }
}
