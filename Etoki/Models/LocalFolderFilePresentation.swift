import Foundation

enum LocalFolderFilePresentation {
    static func hasOlderCopy(_ entry: LocalFolderEntry, existingIds: Set<String>) -> Bool {
        entry.olderItemIds.contains { existingIds.contains($0) }
    }
    static func isVisible(_ entry: LocalFolderEntry, loaded: Bool, existingIds: Set<String>) -> Bool {
        guard loaded else { return false }
        if entry.isMissing { return hasCopy(entry, existingIds: existingIds) }
        return entry.failure != nil || hasOlderCopy(entry, existingIds: existingIds)
            || entry.itemId.map { !existingIds.contains($0) } == true
    }
    static func errors(local: String? = nil, coordinator: String?, displayedSentence: String? = nil) -> [String] {
        var messages: [String] = []
        for message in [local, coordinator].compactMap({ $0 }) where message != displayedSentence {
            if !messages.contains(message) { messages.append(message) }
        }
        return messages
    }
    static func hasCopy(_ entry: LocalFolderEntry, existingIds: Set<String>) -> Bool {
        entry.itemId.map { existingIds.contains($0) } == true || hasOlderCopy(entry, existingIds: existingIds)
    }
    /// Under a minute reads "just now", never "in 0 seconds".
    static func checkedText(_ date: Date?, now: Date = Date()) -> String {
        guard let date, now.timeIntervalSince(date) >= 60 else { return "just now" }
        return RelativeDateTimeFormatter().localizedString(for: date, relativeTo: now)
    }

    static func idleSentence(name: String, checked: String, new: Int, missing: Int, failed: Int) -> String {
        var counts: [String] = []
        if new > 0 { counts.append("\(new) new") }
        if missing > 0 { counts.append("\(missing) missing") }
        if failed > 0 { counts.append("\(failed) couldn't be read") }
        let base = "\(name) · Checked \(checked)"
        return counts.isEmpty ? base : base + " · " + counts.joined(separator: ", ")
    }
    static func canImport(_ entry: LocalFolderEntry) -> Bool { !entry.isMissing }
}
