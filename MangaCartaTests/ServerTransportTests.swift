import Foundation
import Testing
@testable import MangaCarta

@Suite struct ServerTransportTests {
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
}
