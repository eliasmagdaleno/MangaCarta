#if DEBUG
import Foundation

/// Supplied by the UI runner. No catalog, image or server address ships in Release.
enum ServerSourceUITestFixture {
    static var isRequested: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-uitest-server-fixture"), index + 1 < arguments.count else { return false }
        return arguments[index + 1] == "komga"
    }

    struct Storage {
        let defaults: UserDefaults
        let directory: URL
        let registry: SourceRegistry
        let credentials: ServerCredentialStore
        let transport: Transport
    }

    @MainActor static func storage() throws -> Storage {
        guard let encoded = ProcessInfo.processInfo.environment["MANGACARTA_UI_SERVER_FIXTURE_BASE64"],
              let bytes = Data(base64Encoded: encoded) else { throw ServerError.incomplete }
        let paths = try JSONDecoder().decode([String: String].self, from: bytes)
        let token = UUID().uuidString
        let defaults = UserDefaults(suiteName: "server-ui-\(token)")!
        defaults.set(ReadingMode.leftToRight.rawValue, forKey: ReadingModeStore.defaultKey)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ServerUI-\(token)")
        let local = LocalLibraryStore(root: directory.appendingPathComponent("LocalLibrary"))
        return Storage(defaults: defaults, directory: directory,
            registry: SourceRegistry(sources: [LocalSource(store: local)], defaults: defaults),
            credentials: ServerCredentialStore(dataStore: Secrets(),
                markerStore: MALInMemoryInstallationMarkerStore(marker: "fixture")), transport: Transport(paths: paths))
    }

    struct Transport: ServerTransport, URLSessionDataFetching {
        let paths: [String: String]
        func get(_ url: URL) throws -> Data {
            guard let text = paths[url.path] else { throw ServerError.unreachable }
            return Data(text.utf8)
        }
        func fetch(_ request: URLRequest) throws -> URLSessionFetchResult {
            guard let url = request.url, let text = paths[url.path], let bytes = Data(base64Encoded: text)
            else { throw ServerError.unreachable }
            return URLSessionFetchResult(data: bytes,
                response: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                connectedPeerAddress: "127.0.0.1", resourceFetchType: .networkLoad)
        }
    }

    private final class Secrets: ServerCredentialDataStore, @unchecked Sendable {
        private let lock = NSLock()
        private var items: [String: Data] = [:]
        func read(account: String) -> Data? { lock.withLock { items[account] } }
        func replace(_ data: Data, account: String) { lock.withLock { items[account] = data } }
        func delete(account: String) { lock.withLock { items[account] = nil } }
        func deleteAllServerItems() { lock.withLock { items.removeAll() } }
    }
}
#endif
