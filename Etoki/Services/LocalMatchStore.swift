import Foundation
import Combine

@MainActor
final class LocalMatchStore: ObservableObject {
    private let directory: URL
    private(set) var records: [WorkID: LocalMatchRecord] = [:]
    private var fileURL: URL { directory.appendingPathComponent("local-matches.json") }

    init(directory: URL = WorkStore.applicationSupportDirectory()) {
        self.directory = directory
        guard let data = try? Data(contentsOf: fileURL),
              let payload = try? JSONDecoder().decode(Persisted.self, from: data), payload.version == 1 else { return }
        records = Dictionary(uniqueKeysWithValues: payload.records.map { ($0.localWorkID, $0) })
    }

    /// Whether `data` is a file this store would load. Duplicates are refused for the reason
    /// `UpdateStateStore.canRead` gives.
    nonisolated static func canRead(_ data: Data) -> Bool {
        guard let payload = try? JSONDecoder().decode(Persisted.self, from: data), payload.version == 1 else { return false }
        return Set(payload.records.map(\.localWorkID)).count == payload.records.count
    }

    func record(for workID: WorkID) -> LocalMatchRecord? { records[workID] }

    func save(_ record: LocalMatchRecord) {
        objectWillChange.send()
        records[record.localWorkID] = record
        persist()
    }

    func markUnmatched(workID: WorkID, at date: Date = Date()) {
        let previous = records[workID]
        save(LocalMatchRecord(localWorkID: workID, confirmedAt: date, status: .unmatched,
                              evidence: previous?.evidence ?? []))
    }

    func remove(workID: WorkID) {
        objectWillChange.send()
        records[workID] = nil
        persist()
    }

    private func persist() {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(Persisted(version: 1, records: Array(records.values)))
                .write(to: fileURL, options: .atomic)
        } catch { /* Keep in-memory intent; a later write can retry. */ }
    }

    private struct Persisted: Codable { let version: Int; let records: [LocalMatchRecord] }
}
