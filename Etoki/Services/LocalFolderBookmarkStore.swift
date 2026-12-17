import Foundation

@MainActor
final class LocalFolderBookmarkStore: ObservableObject {
    enum StoreError: Error, Equatable {
        case unreadable
        case invalidPath
        case write(String)
    }

    @Published private(set) var folders: [LocalFolderRecord] = []
    private let directory: URL
    private var loadError: StoreError?
    private var fileURL: URL { directory.appendingPathComponent("local-folder.json") }

    init(directory: URL = WorkStore.applicationSupportDirectory()) {
        self.directory = directory
        load()
    }

    func save(_ folders: [LocalFolderRecord]) throws {
        if let loadError { throw loadError }
        guard Self.validPaths(folders) else { throw StoreError.invalidPath }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(Persisted(version: 1, folders: folders))
            try data.write(to: fileURL, options: .atomic)
        } catch {
            throw StoreError.write(error.localizedDescription)
        }
        self.folders = folders
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let payload = try JSONDecoder().decode(Persisted.self, from: Data(contentsOf: fileURL))
            guard payload.version == 1, Self.validPaths(payload.folders) else { throw StoreError.unreadable }
            folders = payload.folders
        } catch {
            let timestamp = ISO8601DateFormatter().string(from: Date())
            let quarantine = directory.appendingPathComponent("local-folder.json.corrupt-\(timestamp)-\(UUID().uuidString)")
            // If moving fails, block writes anyway so the original cannot be overwritten.
            try? FileManager.default.moveItem(at: fileURL, to: quarantine)
            loadError = .unreadable
        }
    }

    private static func validPaths(_ folders: [LocalFolderRecord]) -> Bool {
        folders.allSatisfy { $0.entries.allSatisfy { LocalFolderEntry.isRelativePath($0.path) } }
    }

    private struct Persisted: Codable {
        let version: Int
        let folders: [LocalFolderRecord]
    }
}
