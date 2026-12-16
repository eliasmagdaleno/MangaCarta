import Foundation

enum ServerAuthMode: String, Codable, Sendable { case none, basic }
enum ServerFlavour: String, Codable, Sendable { case opds, komga }

struct ServerRecord: Codable, Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    var id = UUID()
    var name: String
    var catalogURL: URL
    var authMode: ServerAuthMode = .none
    var username: String?
    var flavour: ServerFlavour = .opds
    var addedAt = Date()
    var allowsCleartext = false
    /// Key-free capability snapshot. Restoring a server never probes the network.
    var catalog: ServerCatalog?

    var sourceID: String { "server:\(id.uuidString.lowercased())" }
    var description: String { "ServerRecord(\(sourceID), <redacted>)" }
    var debugDescription: String { description }
}

enum ServerStoreError: Error { case corruptOrUnsupported }

/// Non-secret configuration only. A removed server leaves an identity tombstone.
actor ServerStore {
    private struct Envelope: Codable {
        var version = 1
        var servers: [ServerRecord] = []
        var knownServerIDs: Set<UUID> = []
    }
    private let file: URL

    init(directory: URL) { file = directory.appendingPathComponent("servers.json") }

    func records() throws -> [ServerRecord] { try read().servers }
    func knownServerIDs() throws -> Set<UUID> { try read().knownServerIDs }

    func upsert(_ record: ServerRecord) throws {
        var envelope = try read()
        if let index = envelope.servers.firstIndex(where: { $0.id == record.id }) {
            envelope.servers[index] = record
        } else {
            envelope.servers.append(record)
        }
        envelope.knownServerIDs.insert(record.id)
        try write(envelope)
    }

    func remove(id: UUID) throws {
        var envelope = try read()
        envelope.servers.removeAll { $0.id == id }
        envelope.knownServerIDs.insert(id)
        try write(envelope)
    }

    private func read() throws -> Envelope {
        guard FileManager.default.fileExists(atPath: file.path) else { return Envelope() }
        let data = try Data(contentsOf: file)
        do {
            let envelope = try JSONDecoder().decode(Envelope.self, from: data)
            guard envelope.version == 1 else { throw ServerStoreError.corruptOrUnsupported }
            return envelope
        } catch { throw ServerStoreError.corruptOrUnsupported }
    }

    private func write(_ envelope: Envelope) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(envelope).write(to: file, options: .atomic)
    }
}
