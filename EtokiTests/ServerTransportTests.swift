import Foundation
import Testing
@testable import Etoki

@Suite(.serialized) struct ServerTransportTests {
    @Test func basicAndNoneAuth() throws {
        var record = ServerRecord(name: "LAN", catalogURL: URL(string: "https://server.local/opds")!,
                                  authMode: .basic, username: "reader")
        let credential = ServerCredential(password: "päss", pathKey: nil)
        let request = try ServerRequestPolicy.authorizedRequest(for: record.catalogURL, record: record, credential: credential)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Basic " + Data("reader:päss".utf8).base64EncodedString())
        #expect(request.httpShouldHandleCookies == false)
        #expect(throws: ServerError.unauthorized) {
            try ServerRequestPolicy.authorizedRequest(for: record.catalogURL, record: record, credential: nil)
        }
        record.authMode = .none
        #expect(try ServerRequestPolicy.authorizedRequest(for: record.catalogURL, record: record,
                                                         credential: credential).value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func sameOriginRedirectsOnly() throws {
        let record = ServerRecord(name: "LAN", catalogURL: URL(string: "https://server.local/opds")!)
        #expect(try ServerRequestPolicy.authorizedRequest(for: URL(string: "https://server.local:443/next")!,
                                                         record: record, credential: nil).url?.path == "/next")
        for text in ["https://evil.local/next", "http://server.local/next", "https://server.local:444/next",
                     "https://user@server.local/next", "file:///next", "https://server.local/a%5Cb"] {
            #expect(throws: ServerError.self) {
                try ServerRequestPolicy.authorizedRequest(for: URL(string: text)!, record: record, credential: nil)
            }
        }
    }

    @Test func pathAndQueryKeysSubstitutedOnlyInRequest() throws {
        let record = ServerRecord(name: "Kavita", catalogURL: URL(string: "https://server.local/api/opds/{key}")!)
        let url = URL(string: "https://server.local/api/opds/{key}/cover?apiKey={key}")!
        let key = "a/b&+?#%"
        let request = try ServerRequestPolicy.authorizedRequest(for: url, record: record,
            credential: ServerCredential(password: nil, pathKey: key))
        let destination = try #require(request.url)
        let components = try #require(URLComponents(url: destination, resolvingAgainstBaseURL: true))
        #expect(components.queryItems?.first?.value == key)
        #expect(components.percentEncodedPath.contains("a%2Fb%26%2B%3F%23%25"))
        #expect(!url.absoluteString.contains("a%2F"))
        #expect(try ServerRequestPolicy.redactedHref(request.url!.absoluteString, record: record, pathKey: key)
            == "/api/opds/{key}/cover?apiKey={key}")
        #expect(throws: ServerError.unauthorized) {
            try ServerRequestPolicy.authorizedRequest(for: url, record: record, credential: nil)
        }
    }

    @Test func cleartextIsRestrictedToLAN() throws {
        for host in ["192.168.1.2", "10.0.0.2", "172.16.0.2", "127.0.0.1", "server", "server.local", "[::1]"] {
            let record = ServerRecord(name: "LAN", catalogURL: URL(string: "http://\(host)/opds")!, allowsCleartext: true)
            _ = try ServerRequestPolicy.authorizedRequest(for: record.catalogURL, record: record, credential: nil)
        }
        for host in ["example.org", "100.64.0.1", "8.8.8.8", "172.32.0.1"] {
            let record = ServerRecord(name: "Public", catalogURL: URL(string: "http://\(host)/opds")!, allowsCleartext: true)
            #expect(throws: ServerError.cleartextRefused) {
                try ServerRequestPolicy.authorizedRequest(for: record.catalogURL, record: record, credential: nil)
            }
        }
    }

    @Test func redirectDelegateRefusesOriginChangesAndBoundsHops() throws {
        let record = ServerRecord(name: "Home", catalogURL: URL(string: "https://server.local/opds")!,
                                  authMode: .basic, username: "reader")
        let delegate = ServerDataLoad(record: record, credential: ServerCredential(password: "secret", pathKey: nil))
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let task = session.dataTask(with: record.catalogURL)
        let response = HTTPURLResponse(url: record.catalogURL, statusCode: 302, httpVersion: nil, headerFields: nil)!
        for _ in 0..<5 {
            delegate.urlSession(session, task: task, willPerformHTTPRedirection: response,
                newRequest: URLRequest(url: URL(string: "https://server.local:443/next")!)) { request in
                #expect(request?.value(forHTTPHeaderField: "Authorization") != nil)
            }
        }
        delegate.urlSession(session, task: task, willPerformHTTPRedirection: response,
            newRequest: URLRequest(url: record.catalogURL)) { #expect($0 == nil) }
        let other = ServerDataLoad(record: record, credential: nil)
        other.urlSession(session, task: task, willPerformHTTPRedirection: response,
            newRequest: URLRequest(url: URL(string: "https://evil.local/next")!)) { #expect($0 == nil) }
    }

    @Test func errorsAndLimitsAreBounded() async throws {
        let record = ServerRecord(name: "Home", catalogURL: URL(string: "https://server.local/opds")!)
        let credentials = ServerCredentialStore(dataStore: ServerTestSecrets(),
            markerStore: MALInMemoryInstallationMarkerStore(marker: "installed"))
        let transport = URLSessionServerTransport(record: record, credentials: credentials, configuration: {
            let config = URLSessionConfiguration.ephemeral
            config.protocolClasses = [ServerWireProtocol.self]
            return config
        })
        for (status, headers, expected) in [
            (401, [:], ServerError.unauthorized), (403, [:], .unauthorized),
            (404, ["WWW-Authenticate": "Basic realm=server"], .unauthorized),
            (404, [:], .httpStatus(404))
        ] {
            ServerWireProtocol.state.set(status: status, headers: headers)
            await #expect(throws: expected) { try await transport.get(record.catalogURL) }
        }
        ServerWireProtocol.state.set(status: 200, bytes: Data(repeating: 32, count: OPDSFeedParser.maximumBytes + 1))
        await #expect(throws: ServerError.tooLarge) { try await transport.get(record.catalogURL) }
        ServerWireProtocol.state.set(status: 200, error: URLError(.cannotConnectToHost))
        await #expect(throws: ServerError.unreachable) { try await transport.get(record.catalogURL) }
        ServerWireProtocol.state.set(status: 200, error: URLError(.serverCertificateUntrusted))
        await #expect(throws: ServerError.certificateUntrusted) { try await transport.get(record.catalogURL) }
    }
}

private final class ServerWireState: @unchecked Sendable {
    private let lock = NSLock()
    private var response = (200, [String: String](), Data(), Optional<URLError>.none)
    func set(status: Int, headers: [String: String] = [:], bytes: Data = Data(), error: URLError? = nil) {
        lock.withLock { response = (status, headers, bytes, error) }
    }
    func get() -> (Int, [String: String], Data, URLError?) { lock.withLock { response } }
}

private final class ServerWireProtocol: URLProtocol {
    static let state = ServerWireState()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (status, headers, bytes, error) = Self.state.get()
        if let error { client?.urlProtocol(self, didFailWithError: error); return }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: bytes)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

extension ServerTransportTests {
    @Test func nativeRatingFailuresNeverRequireSignIn() async throws {
        let record = ServerRecord(name: "Home", catalogURL: URL(string: "https://server.local/opds")!)
        let credentials = ServerCredentialStore(dataStore: ServerTestSecrets(),
            markerStore: MALInMemoryInstallationMarkerStore(marker: "installed"))
        let calls = RatingSignInCalls()
        let transport = URLSessionServerTransport(record: record, credentials: credentials, configuration: {
            let config = URLSessionConfiguration.ephemeral
            config.protocolClasses = [ServerWireProtocol.self]
            return config
        }, signInRequired: { _ in await calls.record() })
        for status in [401, 403, 404, 500] {
            ServerWireProtocol.state.set(status: status)
            #expect(try await KomgaRating.read(record.catalogURL, transport: transport) == .unreadable)
            #expect(await calls.count == 0)
        }
        ServerWireProtocol.state.set(status: 200, error: URLError(.timedOut))
        #expect(try await KomgaRating.read(record.catalogURL, transport: transport) == .unreadable)
        #expect(await calls.count == 0)
        ServerWireProtocol.state.set(status: 401)
        await #expect(throws: ServerError.unauthorized) { try await transport.get(record.catalogURL) }
        #expect(await calls.count == 1)
    }
}

private actor RatingSignInCalls {
    private(set) var count = 0
    func record() { count += 1 }
}
