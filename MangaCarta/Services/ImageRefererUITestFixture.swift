#if DEBUG
import Foundation
import SwiftUI

/// Hermetic transport for the real reader's Retry buttons. It never opens a socket.
@MainActor
enum ImageRefererUITestFixture {
    static let sourceID = "uitest:referer-reader"
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-uitest-image-referer-reader") }
    static let chapter = Chapter(id: "one", number: "1", title: nil, date: nil)
    static let manga = Manga(id: "one", sourceId: sourceID, title: "Referer retry fixture", description: "",
                             status: "completed", year: nil, coverURL: nil, malId: nil)

    struct Storage {
        let defaults: UserDefaults
        let directory: URL
        let registry: SourceRegistry
        let cache: ImageCache
        let state: Requests
    }

    @MainActor final class Requests: ObservableObject {
        @Published private(set) var attempts = 0
        @Published private(set) var invalid = 0
        @Published private(set) var successes = 0
        var summary: String { "attempts=\(attempts);invalid=\(invalid);successes=\(successes)" }

        func record(valid: Bool, succeeded: Bool) {
            attempts += 1
            if !valid { invalid += 1 }
            if succeeded { successes += 1 }
        }
    }

    static func storage() throws -> Storage {
        let token = UUID().uuidString
        let defaults = UserDefaults(suiteName: "referer-reader-ui.\(token)")!
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-uitest-image-referer-mode"), index + 1 < arguments.count {
            defaults.set(arguments[index + 1], forKey: ReadingModeStore.defaultKey)
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("RefererReaderUI-\(token)")
        let declaration = try SourceDeclarationValidator.validate(json: Data("""
        {
          "localId":"referer-reader", "name":"Referer reader", "engine":"fixture", "adult":"none",
          "configuration":{},
          "capabilities":{"search":true,"popular":true,"detail":true,"chapters":true,"pages":true},
          "languages":{"mode":"fixed","values":["en"]},
          "network":{"httpOrigins":["https://reader.fixture.invalid"],
                     "assetOrigins":["https://images.fixture.invalid"],
                     "imageReferer":{"origin":"https://reader.fixture.invalid",
                                     "destinations":["https://images.fixture.invalid"]}},
          "hostAPI":{"minimum":"1.6","maximumExclusive":"2.0"}
        }
        """.utf8), qualifiedId: QualifiedSourceID(rawValue: sourceID)).get()
        let lifecycle = SourceLifecycleRegistry()
        try lifecycle.register(declaration)
        let source = ExtensionSource(declaration: declaration, script: """
          registerEngine('fixture', {invoke:function() {
            return {ok:true,value:{items:[{url:'https://images.fixture.invalid/retry.png'}]}};
          }});
        """, isNSFW: false, lifecycle: lifecycle, host: NoCapabilities())
        let state = Requests()
        let cache = ImageCache(directory: directory.appendingPathComponent("Images"),
                               resolver: Resolver(), sessionFetcher: Transport(state: state))
        return Storage(defaults: defaults, directory: directory,
                       registry: SourceRegistry(sources: [source], defaults: defaults), cache: cache, state: state)
    }

    struct Reader: View {
        let storage: Storage
        @ObservedObject var state: Requests

        var body: some View {
            if let source = storage.registry.source(id: sourceID) {
                ReaderView(manga: manga, chapter: chapter, source: source, imageCache: storage.cache, chapters: [chapter])
                    .overlay(alignment: .bottomLeading) {
                        Text(state.summary).font(.caption2).allowsHitTesting(false)
                            .accessibilityIdentifier("refererFixture.requests")
                    }
            } else {
                Text("Fixture Source unavailable")
            }
        }
    }

    private final class NoCapabilities: ExtensionSourceHosting {
        func capabilities(for declaration: SourceDeclaration, operation: SourceOperation,
                          invocationID: UUID) -> [ExtensionHostCapability] { [] }
    }

    private struct Resolver: HostNameResolving {
        func addresses(for host: String) async throws -> [String] { ["93.184.216.34"] }
    }

    private actor Transport: URLSessionDataFetching {
        let state: Requests
        private var attempts = 0
        init(state: Requests) { self.state = state }

        func fetch(_ request: URLRequest) async throws -> URLSessionFetchResult {
            attempts += 1
            let valid = request.value(forHTTPHeaderField: "Referer") == "https://reader.fixture.invalid/"
                && request.value(forHTTPHeaderField: "Cookie") == nil
            // The first preload and rendered load fail. Only the user's real Retry action
            // can make the third request; a chrome toggle cannot satisfy the UI test.
            let succeeded = attempts > 2 && valid
            await state.record(valid: valid, succeeded: succeeded)
            guard succeeded else { throw URLError(.badServerResponse) }
            let data = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")!
            return URLSessionFetchResult(data: data,
                response: HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                connectedPeerAddress: "93.184.216.34", resourceFetchType: .networkLoad)
        }
    }
}
#endif
