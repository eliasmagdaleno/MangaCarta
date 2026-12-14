import Foundation
import Testing
@testable import MangaCarta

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
}
