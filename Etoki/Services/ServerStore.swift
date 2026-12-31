import CryptoKit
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
        /// Which identity an address last had, so adding a removed server again reconnects its
        /// titles. Optional: files written before this have none.
        var identities: [String: UUID]?
    }
    private let file: URL

    init(directory: URL) { file = Self.file(in: directory) }

    /// Where the app keeps its servers, inside its data folder. The one place that says so: a backup
    /// that looked in the folder above found no servers, and restored none.
    static func directory(in root: URL) -> URL { root.appendingPathComponent("Servers", isDirectory: true) }

    private static func file(in directory: URL) -> URL { directory.appendingPathComponent("servers.json") }

    /// Every address's fingerprint and identity, for a backup. No address, name or sign-in.
    static func identities(in directory: URL) -> [String: UUID] {
        guard let envelope = try? read(file(in: directory)) else { return [:] }
        let saved = envelope.servers.map { (fingerprint(of: $0.catalogURL), $0.id) }
        return (envelope.identities ?? [:]).merging(saved) { $1 }
    }

    /// Adds identities from a backup, so adding one of those servers here reconnects its titles.
    /// What this device already knows wins. Runs before any store exists.
    static func remember(_ identities: [String: UUID], in directory: URL) throws {
        let file = file(in: directory)
        // Unreadable is left alone: writing here would destroy it.
        guard !identities.isEmpty, var envelope = try? read(file) else { return }
        envelope.identities = Self.identities(in: directory).merging(identities) { known, _ in known }
        envelope.knownServerIDs.formUnion(identities.values)
        try write(envelope, to: file)
    }

    func records() throws -> [ServerRecord] { try read().servers }
    func knownServerIDs() throws -> Set<UUID> { try read().knownServerIDs }

    /// The identity a removed server at this address had. Nil while a saved server still uses it.
    func reusableID(for url: URL) throws -> UUID? {
        let envelope = try read()
        guard let id = envelope.identities?[Self.fingerprint(of: url)],
              !envelope.servers.contains(where: { $0.id == id }) else { return nil }
        return id
    }

    /// Recognizes an address without storing it: a removed server's address is not kept. The
    /// scheme is left out, so a server that moves to HTTPS is still the same one.
    static func fingerprint(of url: URL) -> String {
        let parts = URLComponents(url: url, resolvingAgainstBaseURL: true)
        var path = parts?.path ?? ""
        while path.hasSuffix("/") { path.removeLast() }
        let port = parts?.port.flatMap { [80, 443].contains($0) ? nil : ":\($0)" } ?? ""
        let address = (parts?.host?.lowercased() ?? "") + port + path + (parts?.query.map { "?\($0)" } ?? "")
        return SHA256.hash(data: Data(address.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func upsert(_ record: ServerRecord) throws {
        var envelope = try read()
        if let index = envelope.servers.firstIndex(where: { $0.id == record.id }) {
            envelope.servers[index] = record
        } else {
            envelope.servers.append(record)
        }
        envelope.knownServerIDs.insert(record.id)
        envelope.identities = (envelope.identities ?? [:]).merging([Self.fingerprint(of: record.catalogURL): record.id]) { $1 }
        try write(envelope)
    }

    func remove(id: UUID) throws {
        var envelope = try read()
        for record in envelope.servers where record.id == id {
            envelope.identities = (envelope.identities ?? [:]).merging([Self.fingerprint(of: record.catalogURL): id]) { $1 }
        }
        envelope.servers.removeAll { $0.id == id }
        envelope.knownServerIDs.insert(id)
        try write(envelope)
    }

    private func read() throws -> Envelope { try Self.read(file) }
    private func write(_ envelope: Envelope) throws { try Self.write(envelope, to: file) }

    private static func read(_ file: URL) throws -> Envelope {
        guard FileManager.default.fileExists(atPath: file.path) else { return Envelope() }
        let data = try Data(contentsOf: file)
        do {
            let envelope = try JSONDecoder().decode(Envelope.self, from: data)
            guard envelope.version == 1 else { throw ServerStoreError.corruptOrUnsupported }
            return envelope
        } catch { throw ServerStoreError.corruptOrUnsupported }
    }

    private static func write(_ envelope: Envelope, to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(envelope).write(to: file, options: .atomic)
    }
}
