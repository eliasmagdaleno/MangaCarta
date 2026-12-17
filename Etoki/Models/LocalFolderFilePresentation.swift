import Foundation

enum LocalFolderFilePresentation {
    static func hasOlderCopy(_ entry: LocalFolderEntry, existingIds: Set<String>) -> Bool {
        entry.olderItemIds.contains { existingIds.contains($0) }
    }
    static func isVisible(_ entry: LocalFolderEntry, loaded: Bool, existingIds: Set<String>) -> Bool {
        loaded && (entry.isMissing || entry.failure != nil || hasOlderCopy(entry, existingIds: existingIds)
            || entry.itemId.map { !existingIds.contains($0) } == true)
    }
    static func canImport(_ entry: LocalFolderEntry) -> Bool { !entry.isMissing }
}
