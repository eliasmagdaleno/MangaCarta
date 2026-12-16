import Foundation
import Security

struct ServerCredential: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    var password: String?
    var pathKey: String?
    var description: String { "ServerCredential(<redacted>)" }
    var debugDescription: String { description }
}

enum ServerCredentialError: Error { case inaccessible, corrupt }

protocol ServerCredentialDataStore: Sendable {
    func read(account: String) throws -> Data?
    func replace(_ data: Data, account: String) throws
    func delete(account: String) throws
    func deleteAllServerItems() throws
}

actor ServerCredentialStore {
    private let dataStore: any ServerCredentialDataStore
    private let markerStore: any MALInstallationMarkerStore

    init(dataStore: any ServerCredentialDataStore, markerStore: any MALInstallationMarkerStore) {
        self.dataStore = dataStore
        self.markerStore = markerStore
    }

    func load(serverID: UUID) throws -> ServerCredential? {
        try protectInstallation()
        let password = try read(serverID, suffix: "password")
        let key = try read(serverID, suffix: "pathKey")
        guard password != nil || key != nil else { return nil }
        return ServerCredential(password: password, pathKey: key)
    }

    func save(_ credential: ServerCredential, serverID: UUID) throws {
        try protectInstallation()
        try replace(credential.password, id: serverID, suffix: "password")
        try replace(credential.pathKey, id: serverID, suffix: "pathKey")
    }

    func delete(serverID: UUID) throws {
        try protectInstallation()
        try dataStore.delete(account: account(serverID, "password"))
        try dataStore.delete(account: account(serverID, "pathKey"))
    }

    private func protectInstallation() throws {
        guard markerStore.loadMarker() == nil else { return }
        try dataStore.deleteAllServerItems()
        markerStore.saveMarker(UUID().uuidString)
    }

    private func account(_ id: UUID, _ suffix: String) -> String {
        "server.\(id.uuidString.lowercased()).\(suffix)"
    }

    private func read(_ id: UUID, suffix: String) throws -> String? {
        guard let data = try dataStore.read(account: account(id, suffix)) else { return nil }
        guard let value = String(data: data, encoding: .utf8) else { throw ServerCredentialError.corrupt }
        return value
    }

    private func replace(_ value: String?, id: UUID, suffix: String) throws {
        let key = account(id, suffix)
        if let value { try dataStore.replace(Data(value.utf8), account: key) }
        else { try dataStore.delete(account: key) }
    }
}

/// The injected operation boundary also lets tests inspect the actual SecItem dictionaries.
struct ServerKeychainDataStore: ServerCredentialDataStore {
    typealias Copy = @Sendable ([String: Any]) throws -> Any?
    typealias Write = @Sendable ([String: Any], [String: Any]?) throws -> Void
    private let service: String
    private let copy: Copy
    private let write: Write

    init(service: String = Bundle.main.bundleIdentifier ?? "MangaCarta",
         copy: @escaping Copy = { try ServerKeychainDataStore.copyItem($0) },
         write: @escaping Write = { try ServerKeychainDataStore.writeItem($0, $1) }) {
        self.service = service
        self.copy = copy
        self.write = write
    }

    private func base(_ account: String? = nil) -> [String: Any] {
        var query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                  kSecAttrService as String: service,
                                  kSecAttrSynchronizable as String: false]
        if let account { query[kSecAttrAccount as String] = account }
        return query
    }

    func read(account: String) throws -> Data? {
        var query = base(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        return try copy(query) as? Data
    }

    func replace(_ data: Data, account: String) throws {
        let attributes: [String: Any] = [kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        try write(base(account), attributes)
    }

    func delete(account: String) throws { try write(base(account), nil) }

    func deleteAllServerItems() throws {
        var query = base()
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitAll
        guard let items = try copy(query) as? [[String: Any]] else { return }
        for item in items {
            if let account = item[kSecAttrAccount as String] as? String, account.hasPrefix("server.") {
                try delete(account: account)
            }
        }
    }

    private static func copyItem(_ query: [String: Any]) throws -> Any? {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw ServerCredentialError.inaccessible }
        return result
    }

    private static func writeItem(_ query: [String: Any], _ attributes: [String: Any]?) throws {
        guard let attributes else {
            let status = SecItemDelete(query as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw ServerCredentialError.inaccessible }
            return
        }
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw ServerCredentialError.inaccessible }
        var addition = query
        attributes.forEach { addition[$0.key] = $0.value }
        guard SecItemAdd(addition as CFDictionary, nil) == errSecSuccess else { throw ServerCredentialError.inaccessible }
    }
}
