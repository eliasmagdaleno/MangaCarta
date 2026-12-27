import Combine
import Foundation

/// Details for imported titles, keyed by the title's `local` manga id.
@MainActor
final class LocalDetailsStore: ObservableObject {
    @Published private(set) var entries: [String: LocalDetails] = [:]
    private let fileURL: URL

    init(directory: URL = WorkStore.applicationSupportDirectory()) {
        fileURL = directory.appendingPathComponent("local-details.json")
        guard let data = try? Data(contentsOf: fileURL),
              let payload = Self.payload(data) else { return }
        entries = payload.entries
    }

    /// Whether `data` is a file this store would load.
    nonisolated static func canRead(_ data: Data) -> Bool { payload(data) != nil }

    private nonisolated static func payload(_ data: Data) -> Persisted? {
        guard let payload = try? JSONDecoder().decode(Persisted.self, from: data), payload.version == 1 else { return nil }
        return payload
    }

    subscript(mangaID: String) -> LocalDetails? { entries[mangaID] }

    func update(_ mangaID: String, _ change: (inout LocalDetails) -> Void) {
        var entry = entries[mangaID] ?? LocalDetails()
        change(&entry)
        guard entry != entries[mangaID] else { return }
        entries[mangaID] = entry
        persist()
    }

    func remove(_ mangaID: String) {
        guard entries.removeValue(forKey: mangaID) != nil else { return }
        persist()
    }

    /// The cover to show in place of the file's own. An adult one follows the reader's setting,
    /// like every other cover that comes from the network.
    func coverURL(for listing: ListingKey?) -> URL? {
        guard let listing, listing.sourceId == LocalSource.sourceID, let entry = entries[listing.mangaId],
              !entry.usesFileCover, let found = entry.found,
              !found.isAdult || AdultContentSetting.current() else { return nil }
        return found.coverURL
    }

    private func persist() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(Persisted(version: 1, entries: entries)).write(to: fileURL, options: .atomic)
        } catch { /* Kept in memory; a later write can retry. */ }
    }

    private struct Persisted: Codable { let version: Int; let entries: [String: LocalDetails] }
}
