import Foundation
import Testing
@testable import Etoki

@Suite struct ServerStoreTests {
    @Test func roundTripsAndRefusesUnknownVersion() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ServerStore(directory: directory)
        #expect(try await store.records().isEmpty)
        let first = ServerRecord(name: "One", catalogURL: URL(string: "https://server.local/opds")!)
        let second = ServerRecord(name: "Two", catalogURL: URL(string: "https://other.local/opds")!)
        try await store.upsert(first)
        try await store.upsert(second)
        #expect(try await ServerStore(directory: directory).records() == [first, second])
        let file = directory.appendingPathComponent("servers.json")
        let unknown = Data("{\"version\":99,\"servers\":[],\"knownServerIDs\":[]}".utf8)
        try unknown.write(to: file)
        await #expect(throws: ServerStoreError.self) { try await store.records() }
        await #expect(throws: ServerStoreError.self) { try await store.upsert(first) }
        #expect(try Data(contentsOf: file) == unknown)
        try Data("broken".utf8).write(to: file)
        await #expect(throws: ServerStoreError.self) { try await store.remove(id: first.id) }
        #expect(try String(contentsOf: file, encoding: .utf8) == "broken")
    }

    @Test func removalRetainsOnlyKnownIdentity() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ServerStore(directory: directory)
        let record = ServerRecord(name: "Private library", catalogURL: URL(string: "https://private.local/opds")!)
        try await store.upsert(record)
        try await store.remove(id: record.id)
        let reopened = ServerStore(directory: directory)
        #expect(try await reopened.records().isEmpty)
        #expect(try await reopened.knownServerIDs() == [record.id])
        let bytes = try String(contentsOf: directory.appendingPathComponent("servers.json"), encoding: .utf8)
        #expect(!bytes.contains("private.local"))
        #expect(!bytes.contains("Private library"))
    }

    @Test func anAddressIsRememberedOnlyForARemovedServer() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ServerStore(directory: directory)
        let url = URL(string: "http://NAS.local/opds/")!
        let record = ServerRecord(name: "Home", catalogURL: url)
        #expect(try await store.reusableID(for: url) == nil)
        try await store.upsert(record)
        #expect(try await store.reusableID(for: url) == nil, "a second copy of a saved server is its own server")
        try await store.remove(id: record.id)
        #expect(try await store.reusableID(for: URL(string: "https://nas.local/opds")!) == record.id)
        #expect(try await store.reusableID(for: URL(string: "https://nas.local:8443/opds")!) == nil)
        #expect(try await store.reusableID(for: URL(string: "https://other.local/opds")!) == nil)
    }

    /// A server saved by an earlier version has no remembered address until it is removed.
    @Test func aServerSavedBeforeThisIsRememberedWhenRemoved() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ServerStore(directory: directory)
        let record = ServerRecord(name: "Home", catalogURL: URL(string: "https://nas.local/opds")!)
        try await store.upsert(record)
        let file = directory.appendingPathComponent("servers.json")
        var saved = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        saved["identities"] = nil
        try JSONSerialization.data(withJSONObject: saved).write(to: file)
        #expect(try await store.records() == [record])
        try await store.remove(id: record.id)
        #expect(try await store.reusableID(for: record.catalogURL) == record.id)
    }
}
