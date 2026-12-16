import Foundation
import Security
import Testing
@testable import MangaCarta

final class ServerTestSecrets: ServerCredentialDataStore, @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String: Data] = [:]
    var fails = false
    func read(account: String) throws -> Data? { try lock.withLock { try check(); return items[account] } }
    func replace(_ data: Data, account: String) throws { try lock.withLock { try check(); items[account] = data } }
    func delete(account: String) throws { try lock.withLock { try check(); items[account] = nil } }
    func deleteAllServerItems() throws {
        try lock.withLock { try check(); items = items.filter { !$0.key.hasPrefix("server.") } }
    }
    private func check() throws { if fails { throw ServerCredentialError.inaccessible } }
}

@Suite struct ServerCredentialStoreTests {
    @Test func productionAdapterUsesDeviceOnlyAttributes() throws {
        let probe = ServerKeychainProbe()
        let adapter = ServerKeychainDataStore(service: "test.mangacarta", copy: { _ in nil }, write: { query, attributes in
            probe.capture(query, attributes)
        })
        try adapter.replace(Data("secret".utf8), account: "server.test.password")
        #expect(probe.query[kSecClass as String] as? String == kSecClassGenericPassword as String)
        #expect(probe.query[kSecAttrService as String] as? String == "test.mangacarta")
        #expect(probe.query[kSecAttrSynchronizable as String] as? Bool == false)
        #expect(probe.attributes?[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
    }
    @Test func secretsLiveOnlyInKeychain() async throws {
        let data = ServerTestSecrets()
        let marker = MALInMemoryInstallationMarkerStore(marker: "installed")
        let store = ServerCredentialStore(dataStore: data, markerStore: marker)
        let id = UUID()
        let credential = ServerCredential(password: "PASSWORD_SENTINEL", pathKey: "KEY_SENTINEL")
        try await store.save(credential, serverID: id)
        #expect(try data.read(account: "server.\(id.uuidString.lowercased()).password") == Data("PASSWORD_SENTINEL".utf8))
        #expect(try data.read(account: "server.\(id.uuidString.lowercased()).pathKey") == Data("KEY_SENTINEL".utf8))
        #expect(try await store.load(serverID: id) == credential)
        try await store.delete(serverID: id)
        #expect(try await store.load(serverID: id) == nil)
        #expect(!credential.description.contains("SENTINEL"))
        #expect(!credential.debugDescription.contains("SENTINEL"))
    }

    @Test func reinstallClearsAllServerSecretsBeforeMarkingInstallation() async throws {
        let data = ServerTestSecrets()
        try data.replace(Data("orphan".utf8), account: "server.orphan.password")
        try data.replace(Data("mal".utf8), account: "myanimelist.oauth.credential")
        let marker = MALInMemoryInstallationMarkerStore()
        let store = ServerCredentialStore(dataStore: data, markerStore: marker)
        data.fails = true
        await #expect(throws: ServerCredentialError.self) { try await store.load(serverID: UUID()) }
        #expect(marker.loadMarker() == nil)
        data.fails = false
        #expect(try await store.load(serverID: UUID()) == nil)
        #expect(marker.loadMarker() != nil)
        #expect(try data.read(account: "server.orphan.password") == nil)
        #expect(try data.read(account: "myanimelist.oauth.credential") == Data("mal".utf8))
    }
}

private final class ServerKeychainProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var captured: ([String: Any], [String: Any]?) = ([:], nil)
    var query: [String: Any] { lock.withLock { captured.0 } }
    var attributes: [String: Any]? { lock.withLock { captured.1 } }
    func capture(_ query: [String: Any], _ attributes: [String: Any]?) { lock.withLock { captured = (query, attributes) } }
}
