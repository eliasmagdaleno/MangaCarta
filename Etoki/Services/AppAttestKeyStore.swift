import Foundation

@MainActor
final class AppAttestKeyStore {
    struct Record: Codable {
        let install: UUID
        let key: String
        var attested: Bool
    }

    private let url: URL

    init(directory: URL) {
        url = directory.appendingPathComponent("app-attest-key.json")
    }

    func record(for install: UUID?) -> Record? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        guard let record = try? JSONDecoder().decode(Record.self, from: data), record.install == install else {
            discard()
            return nil
        }
        return record
    }

    func save(_ record: Record) -> Bool {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(record).write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    func discard() {
        try? FileManager.default.removeItem(at: url)
    }
}
