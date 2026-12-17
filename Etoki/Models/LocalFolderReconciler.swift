import Foundation

struct LocalFolderReconciliation: Equatable, Sendable {
    let entries: [LocalFolderEntry]
    let imports: [LocalFolderFile]
    let waitingCount: Int
}

/// Plans imports without touching the library, history, or the filesystem. Import outcomes
/// are folded back one at a time so a coordinator can persist each finished file.
enum LocalFolderReconciler {
    static func reconcile(entries: [LocalFolderEntry], scan: LocalFolderScanResult,
                          existingItemIds: Set<String>, isReaderScan: Bool) -> LocalFolderReconciliation {
        let listed = Set(scan.files.map(\.path))
        var updated = entries.map { entry in
            var entry = entry
            if listed.contains(entry.path) {
                entry.isMissing = false
            } else if scan.isComplete {
                entry.isMissing = true
            }
            return entry
        }
        // Keep the first entry for duplicate paths, matching the previous lookup semantics.
        let byPath = Dictionary(entries.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })
        var imports: [LocalFolderFile] = []
        for file in scan.files {
            if file.isWaiting && !isReaderScan { continue }
            guard let old = byPath[file.path] else {
                imports.append(file)
                continue
            }
            let unchanged = old.size == file.size && old.modifiedAt == file.modifiedAt
            if unchanged {
                // A deliberately deleted copy is never restored by a scan, even Scan now.
                if let id = old.itemId, !existingItemIds.contains(id) { continue }
                if old.failure != nil && isReaderScan { imports.append(file) }
            } else {
                imports.append(file)
            }
        }
        if scan.isComplete { updated = removingMovedEntries(updated) }
        return .init(entries: updated, imports: imports, waitingCount: scan.files.filter(\.isWaiting).count)
    }

    static func recordImport(_ file: LocalFolderFile, itemId: String,
                             entries: [LocalFolderEntry]) -> [LocalFolderEntry] {
        var updated = entries
        let index = updated.firstIndex { $0.path == file.path }
        var entry = index.map { updated[$0] } ?? .init(path: file.path, size: file.size, modifiedAt: file.modifiedAt)
        if let oldId = entry.itemId, oldId != itemId, !entry.olderItemIds.contains(oldId) {
            entry.olderItemIds.append(oldId)
        }
        entry.itemId = itemId
        entry.size = file.size
        entry.modifiedAt = file.modifiedAt
        entry.failure = nil
        entry.isMissing = false
        if let index { updated[index] = entry } else { updated.append(entry) }
        return removingMovedEntries(updated)
    }

    static func recordFailure(_ file: LocalFolderFile, message: String,
                              entries: [LocalFolderEntry]) -> [LocalFolderEntry] {
        var updated = entries
        let index = updated.firstIndex { $0.path == file.path }
        var entry = index.map { updated[$0] } ?? .init(path: file.path, size: file.size, modifiedAt: file.modifiedAt)
        entry.size = file.size
        entry.modifiedAt = file.modifiedAt
        entry.failure = message
        entry.isMissing = false
        if let index { updated[index] = entry } else { updated.append(entry) }
        return updated
    }

    private static func removingMovedEntries(_ entries: [LocalFolderEntry]) -> [LocalFolderEntry] {
        let presentIds = Set(entries.filter { !$0.isMissing }.compactMap(\.itemId))
        return entries.filter { entry in
            guard entry.isMissing, let id = entry.itemId else { return true }
            return !presentIds.contains(id)
        }
    }
}
